---
name: release
description: Release a new version of this Docmost plugin - run the update skill (latest stable Docmost release, every patch in docmost/patches applying again, newest Neo, flake checks, image build and API tests), raise the syntelis version (docmost/syntelis-version), then commit, tag and push. Use when asked to release, publish, cut a version, or update upstream Docmost and ship it.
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

2. **Update.** Follow the `update` skill (`.claude/skills/update/SKILL.md`): note the old versions as in its step 1, then do its steps 2 to 9, with the user's arguments: Docmost to the latest stable release (or the given tag), patches fixed, Neo to the newest revision with its Docmost changes ported, `nix flake check`, `nix run .#test`. Skip its commit (step 10): the release commit below includes it. "Already on Docmost …" is fine: the release then ships our own changes. Always run `nix run .#test` before a release, also when Docmost did not change.

3. **Raise the syntelis version.** Edit `docmost/syntelis-version` (one line, `X.Y.Z`). Read the full version back: `nix eval --raw .#source.version` → `<upstream>+syntelis.<syntelis>`.

4. **Check.** `nix run nixpkgs#alejandra -- -q docmost modules`, then `nix flake check`. If patches changed, update the "What changes" table in `README.md`.

5. **Commit, tag, push.**

   ```bash
   V=$(nix eval --raw .#source.version)
   git add -A
   git commit -m "Release $V" -m "<what changed: upstream vA -> vB, Neo rev, patches fixed, new patches>"
   git tag -a "v$V" -m "Docmost $V"
   git push origin main "v$V"
   ```

   Follow the repository's commit attribution rules. Report the version, the upstream change, which patches needed work, and the test result.
