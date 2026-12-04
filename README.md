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
| [0005](docmost/patches/0005-UI-hide-features-this-build-does-not-include.patch) | Menu entries, buttons and settings for features this build does not include are left out, instead of showing disabled with an upgrade note or as empty pages: AI settings, License & Edition, the space Security tab, member templates and personal spaces in workspace settings, base and template entries in the editor menus, and more. |
| [0006](docmost/patches/0006-Profile-a-member-sees-the-profile-of-a-person-of-the.patch) | A member opens the profile of themselves and of a person who shares a space with them, and gets "Profile not found" for anybody else. Upstream refuses the whole profile (`/api/users/info`, `/users/spaces`, `/users/recent-pages`, 403) to anybody who may not list the workspace's members, so with patch 0001 a member saw an error after clicking an avatar or the author of a page. |
| [0007](docmost/patches/0007-UI-members-get-no-link-to-the-workspace-s-member-lis.patch) | The workspace menu and the breadcrumb of a person's profile offer the link to "Manage members" only to admins; for a member it opened an empty page (the member list answers 403). |

So a member sees whoever shares a space with them, and nobody else. Two consequences:

- Everyone who signs in joins the default **Everyone** group, which is a member of the **General** space, so by default everyone shares General and sees each other. Remove "Everyone" from General (Settings → Spaces → General → Members) if members should not see each other there.
- Neo makes workspace admins members of every space, so every member sees the admins.

Docmost's paid features (SSO providers, MFA, API keys, AI, templates, page permissions, audit logs, …) are not part of this build; patch 0005 leaves their menu entries and buttons out. Sign-in through Neo's tinyauth bridge is not affected.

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

### A second Docmost

Add the plugin a second time with a prefix to get a second, separate Docmost: its own address, database, files and people, with the same setup as Neo's Docmost (sign-in through tinyauth, MCP server, space admin sync) and the same AGPL build.

```toml
[core.plugins.docmost-agpl-dev]
url = "github:syntelis/docmost.neo"
prefix = "dev"

[services.dev-docmost]
enabled = true
# appSecret and dbPassword: press Generate in the web UI
```

It runs at `https://dev-docmost.<domain>` as the containers `dev-docmost`, `dev-docmost-db`, `dev-docmost-redis`, `dev-docmost-sso` and `dev-docmost-mcp`, with its data in `<appdata>/dev-docmost`. Neo loads its image as `dev-docmost-agpl:<nix hash>`. Each prefix gives one more Docmost.

How the copies differ:

- The copy **without** a prefix has the service `docmost-agpl` and replaces the image of Neo's built-in `docmost` service. Neo has that service once per machine.
- A copy **with** a prefix has the service `<prefix>-docmost` instead (`modules/services/docmost/`): a copy of Neo's `nix/services/docmost/` with every name through `plugin.name`, running the image built here. It does not need the copy without a prefix, nor Neo's Docmost.

That copy must follow Neo's changes to its Docmost. The `/update` skill compares the two after each Neo update, and `nix flake check` (`checks.copies`, [`modules/checks.nix`](modules/checks.nix)) evaluates a system with both kinds of copies.

Docmost is compiled by Nix ([`docmost/package.nix`](docmost/package.nix)) as part of the system, so it happens when the system is built (`neo update` / `neo build`), not when it is activated. A build that fails stops the update before anything changes. The build needs a few GB of RAM and some minutes the first time; the npm packages are fetched by a fixed-output derivation pinned in [`docmost/pnpm-deps.hash`](docmost/pnpm-deps.hash).

The image is set on the Docmost container in `neo.core.containerImages`, so Neo loads the finished image into Docker as `docmost-agpl:<nix hash>`, which the Docmost container runs: in the container's preStart (under one lock per image) and already during a switch, while the running Docmost still answers. Afterwards it removes the older tags. There is no loader unit; the one this plugin had could miss a new image during a switch. Switching an existing Docmost to this build keeps all data: the database migrations are the same.

Neo's image updater leaves `docmost-agpl:<nix hash>` out of its pulls. New Docmost versions come with new commits of this plugin instead (next sections).

## Versions

Docmost shows its version as `<upstream>+syntelis.<ours>`, for example `0.97.0+syntelis.0.0.1`. The first part is the Docmost release, the second our own version from [`docmost/syntelis-version`](docmost/syntelis-version), raised with every release of this repository (tagged `v0.97.0+syntelis.0.0.1`). Docmost's "new update" hint compares only the first part.

## Updating Docmost

GitHub only marks stable releases with tags, and a flake input cannot follow "the latest tag", so a plain `nix flake update` cannot move to a new release. One command does it:

```bash
nix run .#update            # latest stable release (or: nix run .#update -- v0.98.0)
nix run .#test              # build the image, run the API tests on localhost
# raise docmost/syntelis-version, commit, tag v<version>, push
```

In Claude Code, the `/update` skill ([`.claude/skills/update`](.claude/skills/update/SKILL.md)) does the update and the checks, including fixing patches that no longer apply and moving to the newest Neo (with its Docmost changes ported to `modules/services/docmost/`). The `/release` skill ([`.claude/skills/release`](.claude/skills/release/SKILL.md)) runs it, then raises the version, tags and pushes.

`update` rewrites the tag in `modules/inputs.nix`, regenerates `flake.nix`, relocks the `docmost` input, builds `.#source` and recomputes `docmost/pnpm-deps.hash` (`nix run .#pnpm-hash`). That build removes the enterprise code and applies every patch without fuzz, so it fails right there if a patch no longer fits or upstream added enterprise code somewhere new.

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
| `nix build .#docmost` | Docmost built from `.#source` with Nix |
| `nix build .#image` | The OCI image (a nix2container manifest; `nix run .#image.copyToDockerDaemon` copies it into Docker) |
| `nix run .#pnpm-hash` | Recomputes `docmost/pnpm-deps.hash` after `pnpm-lock.yaml` changed |
| `nix run .#test` | Builds the image with Nix, loads it and runs [`tests/members.py`](tests/members.py) against it with throwaway Postgres and Redis containers on `127.0.0.1:3999` (`TEST_PORT` to change, `TEST_KEEP=1` to leave it running) |
| `nix run .#update` | Moves to the latest stable Docmost release, builds `.#source`, updates the pnpm hash |
| `nix flake check` | `.#source`, Neo's plugin checks, and `copies`: the system with the plugin twice (no prefix + `dev`) |
| `nix fmt` | Formats the Nix files |

Running the tests against the official image (`python3 tests/members.py docmost/docmost:<version>`) shows the leak the patches close: the member checks fail.

| Path | Role |
|------|------|
| `docmost/source.nix` | Upstream release → enterprise code removed → stand-ins → patches → version stamp |
| `docmost/package.nix` | Docmost built with Nix, and the OCI image (nix2container, set in `neo.core.containerImages`) |
| `docmost/syntelis-version` | Our version (the part after `+syntelis.`) |
| `docmost/pnpm-deps.hash` | Hash of the npm packages in `pnpm-lock.yaml` |
| `docmost/patches/` | Our changes to Docmost, applied in order |
| `docmost/agpl/client-ee/` | AGPL stand-ins for the web app's enterprise modules |
| `docmost/agpl/base-formula/` | Empty AGPL stand-in for the enterprise `@docmost/base-formula` package |
| `modules/services/docmost-agpl/` | Copy without a prefix: points Neo's Docmost at the image |
| `modules/services/docmost/` | Copy with a prefix: a whole Docmost (`<prefix>-docmost`), adapted from Neo's |
| `modules/checks.nix` | `checks.copies` |
| `modules/packages.nix` | `source`, `docmost`, `image`, `update`, `pnpm-hash`, `test` |
| `.claude/skills/update/` | The update procedure (Docmost, patches, Neo) for Claude Code |
| `.claude/skills/release/` | The release procedure for Claude Code |
| `tests/members.py` | API tests |

## Licensing

This repository is licensed under the **GNU Affero General Public License v3.0 only** ([`LICENSE`](LICENSE)), like the AGPL part of Docmost it modifies. Copyright notices and third-party licenses are in [`NOTICE`](NOTICE).

What is and is not included:

- **Docmost's AGPL code** is not copied into this repository; Nix fetches it from the pinned upstream release. The patches in `docmost/patches/` are changes to it and are AGPL-3.0 as well.
- **Docmost's enterprise code** (`apps/client/src/ee`, `packages/ee`, `packages/base-formula`, and the private `apps/server/src/ee` submodule, which public downloads never contain) is under the *Docmost Enterprise License*, which needs a paid subscription. `docmost/source.nix` deletes it before anything is built, and the build fails if any file still carries that license, so it can neither be committed here nor end up in an image.
- **The stand-ins** in `docmost/agpl/` are our own AGPL-3.0 code. AGPL code in Docmost imports names from the enterprise modules; each stand-in provides such a name with the simplest behaviour that means "not available" (a feature check that says no, a component that renders nothing, a page that goes home). They are written from how the AGPL code uses a name, not from the enterprise code.

**If you run this for others** (AGPL-3.0 section 13): everyone using your Docmost over the network must be able to get the source of what runs. Patch 0004 links to this repository from Docmost's settings. If you run your own fork with other changes, point that link at your fork.

"Docmost" is a trademark of Docmost, Inc. This project is not affiliated with or endorsed by Docmost, Inc.
