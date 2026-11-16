---
name: release
description: Release a new version of this Docmost plugin - move to the latest stable Docmost release, make sure every patch in docmost/patches still applies (fixing them if not), run the image build and API tests, raise the syntelis version (docmost/syntelis-version), then commit, tag and push. Use when asked to release, publish, cut a version, or update upstream Docmost and ship it.
---

# Release

A release is one commit on `main`, tagged `v<upstream>+syntelis.<syntelis>` (for example `v0.97.0+syntelis.0.0.2`), which is also the version Docmost shows in its settings. Servers pick it up with their next `neo update`.

The syntelis version in `docmost/syntelis-version` is our own semver, independent of upstream. Every release raises it, also one that only moves to a new upstream release:

- patch (`0.0.1` → `0.0.2`): default; upstream update, patch fixes, small changes
- minor / major: only when the user asks for it

Arguments the user may give: an upstream tag (`v0.98.0`) instead of the latest, or `minor` / `major`. If they say not to push, stop after the commit and tag.

## Steps

Stop and report on any failure you cannot fix; never push a release whose tests failed.

1. **Start clean.** `git status` must be clean and on `main`; `git pull --ff-only`. Uncommitted changes: ask whether they belong in this release.

2. **Update upstream.** `nix run .#update` (or `nix run .#update -- vX.Y.Z`). It rewrites the tag in `modules/inputs.nix`, regenerates `flake.nix`, relocks `docmost`, builds `.#source` (enterprise code removed, patches applied without fuzz) and recomputes `docmost/pnpm-deps.hash`. "Already on Docmost …" is fine: the release then ships our own changes.

3. **If a patch does not apply** (the `.#source` build names it), rebase the series in a scratch clone, as in README → "When a patch no longer applies":

   ```bash
   git clone https://github.com/docmost/docmost "$SCRATCH/docmost" && cd "$SCRATCH/docmost"
   git switch -c neo vX.Y.Z
   git am --3way "$REPO"/docmost/patches/*.patch   # resolve, git add, git am --continue
   rm "$REPO"/docmost/patches/*.patch
   git format-patch --no-signature --zero-commit vX.Y.Z..neo -o "$REPO/docmost/patches"
   ```

   Keep each patch's intent and its one concern; do not merge or split patches. Never read or copy anything from upstream's enterprise directories (`apps/client/src/ee`, `packages/ee`, `packages/base-formula`, `apps/server/src/ee`). If `.#source` fails because new files carry the Enterprise License, remove them in `docmost/source.nix`; if the client then fails in `tsc` with `Cannot find module '…/ee/…'`, add a stand-in under `docmost/agpl/client-ee/` written only from how the AGPL code uses the name (README → Licensing). Rerun `nix build .#source -L` and `nix run .#pnpm-hash` until both pass.

4. **Test.** `nix run .#test`: builds Docmost and the image with Nix (long the first time), loads it and runs `tests/members.py`. All checks must pass. A test that fails because upstream changed an API is a patch to fix (step 3), not a test to loosen.

5. **Raise the syntelis version.** Edit `docmost/syntelis-version` (one line, `X.Y.Z`). Read the full version back: `nix eval --raw .#source.version` → `<upstream>+syntelis.<syntelis>`.

6. **Check.** `nix run nixpkgs#alejandra -- -q docmost modules`, then `nix flake check`. If patches changed, update the "What changes" table in `README.md`.

7. **Commit, tag, push.**

   ```bash
   V=$(nix eval --raw .#source.version)
   git add -A
   git commit -m "Release $V" -m "<what changed: upstream vA -> vB, patches fixed, new patches>"
   git tag -a "v$V" -m "Docmost $V"
   git push origin main "v$V"
   ```

   Follow the repository's commit attribution rules. Report the version, the upstream change, which patches needed work, and the test result.
