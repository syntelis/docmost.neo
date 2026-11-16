# docmost.neo

A [Neo](https://github.com/madebydamo/neo) plugin that runs [Docmost](https://github.com/docmost/docmost) built from its **AGPL-3.0 source only**, with our own changes on top, while tracking Docmost's stable releases.

Neo already ships Docmost (sign-in through tinyauth, MCP server, spaces sync). This plugin keeps all of that and only replaces the Docmost image it runs: instead of the official image, the server builds one from the pinned Docmost release with

- **all enterprise code removed.** Docmost's repository mixes AGPL code with code under the proprietary *Docmost Enterprise License*. None of that ends up here; see [Licensing](#licensing).
- **our patches applied** ([`docmost/patches/`](docmost/patches)).

## What changes

| Patch | Change |
|-------|--------|
| [0001](docmost/patches/0001-Members-cannot-list-workspace-members-invitations-or.patch) | Members (not admins) can no longer list the workspace's members, invitations or groups. |
| [0002](docmost/patches/0002-Search-suggestions-members-only-find-people-and-grou.patch) | @-mentions and the other people/group pickers show members only themselves, the people of the spaces they are in, their own groups and the groups of those spaces. Upstream returns every user's name and email to anyone who types a letter. |
| [0003](docmost/patches/0003-Settings-hide-Members-and-Groups-from-members.patch) | The settings sidebar hides Members and Groups from members. |
| [0004](docmost/patches/0004-Settings-link-to-the-source-of-this-build-AGPL-3.0-s.patch) | Settings shows a "Source code (AGPL-3.0)" link to this repository, as AGPL-3.0 section 13 requires for a modified version. |

So a member sees whoever shares a space with them, and nobody else. Two consequences:

- Everyone who signs in joins the default **Everyone** group, which is a member of the **General** space, so by default everyone shares General and sees each other. Remove "Everyone" from General (Settings → Spaces → General → Members) if members should not see each other there.
- Neo makes workspace admins members of every space, so every member sees the admins.

Docmost's paid features (SSO providers, MFA, API keys, AI, templates, page permissions, audit logs, …) are not part of this build; their menu entries show as unavailable. Sign-in through Neo's tinyauth bridge is not affected.

## Use it on a Neo server

In `settings.toml` (or Settings → System → Plugins in the web UI):

```toml
[core.plugins.docmost-agpl]
url = "github:syntelis/docmost.neo"

[services.docmost]
enabled = true

[services.docmost-agpl]
enabled = true
```

Then update and activate (`neo update`, `neo activate`, or the buttons in the web UI).

What the server does (`docmost-agpl-image`, a Neo setup unit attached to `docker-docmost`):

1. If the image for this exact source (`localhost/docmost-agpl:<version>-<source hash>`) does not exist yet, it builds it with Docmost's own Dockerfile. This needs internet (base images, npm packages), a few GB of RAM and a few minutes.
2. It moves `localhost/docmost-agpl:current`, the tag the Docmost container runs, to that image and restarts Docmost.
3. It removes older builds.

A failed build changes nothing: Docmost keeps running the previous image, the unit shows as failed in the web UI and retries up to four times, 15 minutes apart. Only the very first build has no previous image, so Docmost is unreachable until it finishes. Switching an existing Docmost to this build keeps all data: the database migrations are the same.

Neo's image updater keeps trying to pull `localhost/docmost-agpl:current`; that fails harmlessly (there is no registry at `localhost`), so it never restarts Docmost. New Docmost versions come with new commits of this plugin instead (next section).

## Updating Docmost

GitHub only marks stable releases with tags, and a flake input cannot follow "the latest tag", so a plain `nix flake update` cannot move to a new release. One command does it:

```bash
nix run .#update            # latest stable release (or: nix run .#update -- v0.98.0)
nix run .#test              # build the image, run the API tests on localhost
git commit -am "Docmost vX.Y.Z" && git push
```

`update` rewrites the tag in `modules/inputs.nix`, regenerates `flake.nix`, relocks the `docmost` input and builds `.#source`. That build removes the enterprise code and applies every patch without fuzz, so it fails right there if a patch no longer fits or upstream added enterprise code somewhere new.

Servers pick up the pushed commit with their normal Neo update: `neo update` runs `nix flake update` on the server's config, which moves the plugin to its latest commit, and the next activation builds the new release. Neo does not update this plugin's Docmost on its own beyond that; a scheduled job that runs `nix run .#update` and `nix run .#test` and pushes on success would make it fully automatic.

### When a patch no longer applies

```bash
git clone https://github.com/docmost/docmost && cd docmost
git switch -c neo vX.Y.Z                      # the release that failed
git am --3way /path/to/docmost.neo/docmost/patches/*.patch
# fix the conflict, `git add`, `git am --continue`; repeat for later patches
rm /path/to/docmost.neo/docmost/patches/*.patch
git format-patch --no-signature --zero-commit vX.Y.Z..neo \
  -o /path/to/docmost.neo/docmost/patches
```

Then `nix build .#source` and `nix run .#test` in this repository.

If the build fails in `tsc` with `Cannot find module '…/ee/…'`, upstream's AGPL code started using another enterprise module: add a stand-in for it under [`docmost/agpl/client-ee/`](docmost/agpl/client-ee) (see [Licensing](#licensing) for the rules).

### Change or add a patch

Same flow: clone Docmost at the pinned tag (`grep docmost/docmost modules/inputs.nix`), `git am` the existing patches, commit your change on top (one concern per commit), and export the whole series again with `git format-patch` as above. Add a check for the new behaviour to [`tests/members.py`](tests/members.py).

## Development

| Command | What it does |
|---------|--------------|
| `nix build .#source` | Docmost's AGPL source with the stand-ins and patches; the quick test that everything still applies |
| `nix run .#test` | Builds the image from `.#source` and runs [`tests/members.py`](tests/members.py) against it with throwaway Postgres and Redis containers on `127.0.0.1:3999` (`TEST_PORT` to change, `TEST_KEEP=1` to leave it running) |
| `nix run .#update` | Moves to the latest stable Docmost release and builds `.#source` |
| `nix flake check` | `.#source` plus Neo's plugin checks |
| `nix fmt` | Formats the Nix files |

Running the tests against the official image (`python3 tests/members.py docmost/docmost:<version>`) shows the leak the patches close: the member checks fail.

| Path | Role |
|------|------|
| `docmost/source.nix` | Upstream release → enterprise code removed → stand-ins → patches |
| `docmost/patches/` | Our changes to Docmost, applied in order |
| `docmost/agpl/client-ee/` | AGPL stand-ins for the web app's enterprise modules |
| `docmost/agpl/base-formula/` | Empty AGPL stand-in for the enterprise `@docmost/base-formula` package |
| `modules/services/docmost-agpl/` | The Neo service: options and the image build unit |
| `modules/packages.nix` | `source`, `update`, `test` |
| `tests/members.py` | API tests |

## Licensing

This repository is licensed under the **GNU Affero General Public License v3.0 only** ([`LICENSE`](LICENSE)), like the AGPL part of Docmost it modifies. Copyright notices and third-party licenses are in [`NOTICE`](NOTICE).

What is and is not included:

- **Docmost's AGPL code** is not copied into this repository; Nix fetches it from the pinned upstream release. The patches in `docmost/patches/` are changes to it and are AGPL-3.0 as well.
- **Docmost's enterprise code** (`apps/client/src/ee`, `packages/ee`, `packages/base-formula`, and the private `apps/server/src/ee` submodule, which public downloads never contain) is under the *Docmost Enterprise License*, which needs a paid subscription. `docmost/source.nix` deletes it before anything is built, and the build fails if any file still carries that license, so it can neither be committed here nor end up in an image.
- **The stand-ins** in `docmost/agpl/` are our own AGPL-3.0 code. AGPL code in Docmost imports names from the enterprise modules; each stand-in provides such a name with the simplest behaviour that means "not available" (a feature check that says no, a component that renders nothing, a page that goes home). They are written from how the AGPL code uses a name, not from the enterprise code.

**If you run this for others** (AGPL-3.0 section 13): everyone using your Docmost over the network must be able to get the source of what runs. Patch 0004 links to this repository from Docmost's settings. If you run your own fork with other changes, point that link at your fork.

"Docmost" is a trademark of Docmost, Inc. This project is not affiliated with or endorsed by Docmost, Inc.
