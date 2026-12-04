# SPDX-License-Identifier: AGPL-3.0-only
"""API tests for this build of Docmost (run with `nix run .#test`).

Starts the image with throwaway Postgres and Redis containers on 127.0.0.1,
sets up a workspace with an admin and three members, and checks what each of
them can see:

- alice and bob share the space AB; bob is also in "B only", which alice is
  not in; carol shares no space with anybody; General no longer has the
  default "Everyone" group, so it does not connect them
- members get 403 on the workspace member list, invitations and groups
- @-mention suggestions show members only the people and groups of their spaces
- a member opens the profile of themselves and of a person of their spaces,
  and gets "not found" for anybody else
- a profile shows the viewer only the spaces and the pages the viewer can open
  themselves, so it is no change history of the whole workspace
- the admin still sees everyone
- Docmost reports this build's version (TEST_VERSION, <upstream>+syntelis.<ours>)
  and serves the web app with its runtime config

Run against the official image, the member checks fail: that is the leak the
patches close.
"""
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request

IMAGE = sys.argv[1]
PORT = int(os.environ.get("TEST_PORT", "3999"))
PREFIX = os.environ.get("TEST_PREFIX", "docmost-agpl-test")
VERSION = os.environ.get("TEST_VERSION")
NET, APP, DB, REDIS = PREFIX, f"{PREFIX}-app", f"{PREFIX}-db", f"{PREFIX}-redis"
BASE = f"http://127.0.0.1:{PORT}/api"
PW = "password-123456"
failures = []


def docker(*args, check=True):
    return subprocess.run(["docker", *args], check=check, capture_output=True, text=True).stdout.strip()


def cleanup():
    docker("rm", "-f", APP, DB, REDIS, check=False)
    docker("network", "rm", NET, check=False)


def start():
    cleanup()
    docker("network", "create", NET)
    docker("run", "-d", "--name", DB, "--network", NET, "-e", "POSTGRES_DB=docmost",
           "-e", "POSTGRES_USER=docmost", "-e", "POSTGRES_PASSWORD=pw", "postgres:18")
    docker("run", "-d", "--name", REDIS, "--network", NET, "redis:8-alpine")
    for _ in range(60):
        if subprocess.run(["docker", "exec", DB, "pg_isready", "-q", "-U", "docmost", "-d", "docmost"]).returncode == 0:
            break
        time.sleep(1)
    time.sleep(2)
    docker("run", "-d", "--name", APP, "--network", NET, "-p", f"127.0.0.1:{PORT}:3000",
           "-e", f"APP_URL=http://localhost:{PORT}",
           "-e", "APP_SECRET=0123456789abcdef0123456789abcdef0123",
           "-e", f"DATABASE_URL=postgresql://docmost:pw@{DB}:5432/docmost",
           "-e", f"REDIS_URL=redis://{REDIS}:6379", IMAGE)
    for _ in range(90):
        try:
            with urllib.request.urlopen(BASE + "/health", timeout=2):
                return
        except Exception:
            time.sleep(2)
    print(docker("logs", "--tail", "60", APP, check=False))
    raise SystemExit("Docmost did not become healthy")


def call(path, body=None, token=None):
    req = urllib.request.Request(BASE + path, data=json.dumps(body or {}).encode(),
                                 headers={"Content-Type": "application/json"}, method="POST")
    if token:
        req.add_header("Cookie", f"authToken={token}")
    try:
        with urllib.request.urlopen(req) as r:
            cookies = ";".join(r.headers.get_all("Set-Cookie") or [])
            return r.status, json.loads(r.read() or b"{}"), cookies
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read() or b"{}"), ""


def token_from(cookies):
    for part in cookies.split(";"):
        part = part.strip()
        if part.startswith("authToken=") and len(part) > len("authToken="):
            return part.split("=", 1)[1]
    raise SystemExit(f"no authToken in {cookies!r}")


def login(email):
    status, _, cookies = call("/auth/login", {"email": email, "password": PW})
    assert status == 200, (email, status)
    return token_from(cookies)


def sql(q):
    return docker("exec", DB, "psql", "-U", "docmost", "-d", "docmost", "-tAc", q)


def expect(name, cond, detail=""):
    print(("ok   " if cond else "FAIL ") + name + (f"  [{detail}]" if detail else ""))
    if not cond:
        failures.append(name)


def items(data):
    d = data.get("data", data)
    return d.get("items", d) if isinstance(d, dict) else d


def suggest(tok, query=""):
    s, d, _ = call("/search/suggest", {"query": query, "includeUsers": True,
                                       "includeGroups": True, "limit": 50}, tok)
    assert s == 200, (s, d)
    d = d.get("data", d)
    return sorted(u["name"] for u in d["users"]), sorted(g["name"] for g in d["groups"])


def profile(tok, user_id):
    """The three calls the person profile page makes, as status codes."""
    return tuple(call(p, {"userId": user_id, "limit": 10}, tok)[0]
                 for p in ["/users/info", "/users/spaces", "/users/recent-pages"])


def run():
    s, d, cookies = call("/auth/setup", {"workspaceName": "Test", "name": "Admin",
                                         "email": "admin@t.test", "password": PW})
    assert s == 200, (s, d)
    admin = token_from(cookies)

    for who in ["alice", "bob", "carol"]:
        s, d, _ = call("/workspace/invites/create",
                       {"emails": [f"{who}@t.test"], "role": "member", "groupIds": []}, admin)
        assert s == 200, (s, d)
        inv_id, tok = sql(f"SELECT id || '|' || token FROM workspace_invitations WHERE email = '{who}@t.test'").split("|")
        s, d, _ = call("/workspace/invites/accept",
                       {"invitationId": inv_id, "token": tok, "name": who.title(), "password": PW})
        assert s == 200, (who, s, d)

    alice, carol = login("alice@t.test"), login("carol@t.test")
    uid = {w: sql(f"SELECT id FROM users WHERE email = '{w}@t.test'")
           for w in ["admin", "alice", "bob", "carol"]}

    general = sql("SELECT id FROM spaces WHERE slug = 'general'")
    everyone = sql("SELECT id FROM groups WHERE is_default")
    s, d, _ = call("/spaces/members/remove", {"spaceId": general, "groupId": everyone}, admin)
    expect("admin removes Everyone from General", s == 200, f"{s} {d}")
    s, d, _ = call("/spaces/create", {"name": "AB", "slug": "ab"}, admin)
    assert s == 200, (s, d)
    ab = sql("SELECT id FROM spaces WHERE slug = 'ab'")
    s, d, _ = call("/spaces/members/add", {"spaceId": ab, "userIds": [uid["alice"], uid["bob"]],
                                           "groupIds": [], "role": "writer"}, admin)
    expect("admin adds alice and bob to space AB", s == 200, f"{s} {d}")
    s, d, _ = call("/groups/create", {"name": "Secret group", "userIds": [uid["carol"]]}, admin)
    expect("admin creates a group with carol", s == 200, str(s))

    # A second space that bob is in and alice is not, so that bob's profile has
    # pages alice may not know about.
    s, d, _ = call("/spaces/create", {"name": "B only", "slug": "bonly"}, admin)
    assert s == 200, (s, d)
    bonly = sql("SELECT id FROM spaces WHERE slug = 'bonly'")
    s, d, _ = call("/spaces/members/add", {"spaceId": bonly, "userIds": [uid["bob"]],
                                           "groupIds": [], "role": "writer"}, admin)
    expect("admin adds only bob to space B only", s == 200, f"{s} {d}")
    bob = login("bob@t.test")
    for space, title in [(ab, "Shared page"), (bonly, "Page alice may not see")]:
        s, d, _ = call("/pages/create", {"spaceId": space, "title": title}, bob)
        assert s == 200, (title, s, d)
    # A page of the admin in B only that bob edited, not created.
    s, d, _ = call("/pages/create", {"spaceId": bonly, "title": "Page of the admin"}, admin)
    assert s == 200, (s, d)
    s, d, _ = call("/pages/update", {"pageId": d.get("data", d)["id"],
                                     "title": "Edited by bob"}, bob)
    assert s == 200, (s, d)

    s, d, _ = call("/workspace/members", {"limit": 100}, admin)
    expect("admin lists all members", s == 200 and len(items(d)) == 4, str(s))
    s, d, _ = call("/groups", {}, admin)
    expect("admin lists groups", s == 200, str(s))
    users, _ = suggest(admin)
    expect("admin suggestions show everyone", users == ["Admin", "Alice", "Bob", "Carol"], str(users))

    for path, body in [("/workspace/members", {"limit": 100}), ("/workspace/invites", {}),
                       ("/groups", {}), ("/groups/info", {"groupId": everyone}),
                       ("/groups/members", {"groupId": everyone})]:
        s, _, _ = call(path, body, alice)
        expect(f"member gets 403 on {path}", s == 403, str(s))

    users, groups = suggest(alice)
    # Admin created AB and is its admin, so alice sees admin too.
    expect("alice sees only the people of AB", users == ["Admin", "Alice", "Bob"], str(users))
    expect("alice sees only her groups", groups == ["Everyone"], str(groups))
    users, groups = suggest(carol)
    expect("carol sees only herself", users == ["Carol"], str(users))
    expect("carol sees only her groups", groups == ["Everyone", "Secret group"], str(groups))
    users, _ = suggest(alice, "carol")
    expect("alice cannot find carol by name", users == [], str(users))
    s, _, _ = call("/spaces/members", {"spaceId": ab}, alice)
    expect("alice lists the members of AB", s == 200, str(s))

    expect("alice opens her own profile", profile(alice, uid["alice"]) == (200, 200, 200),
           str(profile(alice, uid["alice"])))
    expect("alice opens bob's profile (they share AB)",
           profile(alice, uid["bob"]) == (200, 200, 200), str(profile(alice, uid["bob"])))
    s, d, _ = call("/users/spaces", {"userId": uid["bob"], "limit": 10}, alice)
    expect("bob's profile shows only AB",
           s == 200 and [sp["slug"] for sp in items(d)] == ["ab"], f"{s} {d}")
    # The profile must not become a change history of the whole workspace: it
    # shows only what the viewer can open themselves.
    s, d, _ = call("/users/recent-pages", {"userId": uid["bob"], "limit": 50}, alice)
    expect("bob's profile shows alice only the pages of AB",
           s == 200 and sorted(p["title"] for p in items(d)) == ["Shared page"], f"{s} {d}")
    s, d, _ = call("/users/recent-pages", {"userId": uid["bob"], "limit": 50}, admin)
    expect("the admin sees all of bob's pages",
           s == 200 and sorted(p["title"] for p in items(d)) ==
           ["Edited by bob", "Page alice may not see", "Shared page"], f"{s} {d}")
    expect("alice does not find carol's profile",
           profile(alice, uid["carol"]) == (404, 404, 404), str(profile(alice, uid["carol"])))
    expect("carol opens her own profile, though she is in no space",
           profile(carol, uid["carol"]) == (200, 200, 200), str(profile(carol, uid["carol"])))
    expect("carol does not find alice's profile",
           profile(carol, uid["alice"]) == (404, 404, 404), str(profile(carol, uid["alice"])))
    expect("the admin opens carol's profile",
           profile(admin, uid["carol"]) == (200, 200, 200), str(profile(admin, uid["carol"])))

    s, d, _ = call("/version", {}, admin)
    current = d.get("data", d).get("currentVersion") if s == 200 else None
    if VERSION:
        expect(f"version is {VERSION}", current == VERSION, f"{s} {current}")
    # The server writes the runtime config into index.html at startup.
    with urllib.request.urlopen(f"http://127.0.0.1:{PORT}/") as r:
        html = r.read().decode()
    expect("web app is served with its config", "window.CONFIG=" in html, html[:80])


try:
    start()
    run()
finally:
    if os.environ.get("TEST_KEEP"):
        print(f"TEST_KEEP set: Docmost stays up on http://localhost:{PORT} (admin@t.test / {PW})")
    else:
        cleanup()

print("\n" + ("ALL PASSED" if not failures else f"{len(failures)} FAILED: {failures}"))
sys.exit(1 if failures else 0)
