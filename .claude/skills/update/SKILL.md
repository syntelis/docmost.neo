---
name: update
description: Update this Docmost plugin to its newest dependencies and prove it still works - move to the latest stable Docmost release, make every patch in docmost/patches apply again (fixing them if not), move to the newest Neo, port changes of Neo's built-in Docmost into the plugin's own copy (modules/services/docmost), then run the flake checks and the image build with API tests, and commit. Use when asked to update, upgrade, bump or refresh Docmost, Neo or the plugin's inputs, or to check the plugin against the latest Neo. Does not tag or push; /release does that.
---

# Update

The plugin depends on two moving things:

- **Docmost** (input `docmost`, a release tag in `modules/inputs.nix`). The patches in `docmost/patches/` must apply to it without fuzz.
- **Neo** (input `neo`). The copy of the plugin without a prefix sets an option of Neo's built-in Docmost (`modules/services/docmost-agpl`). A copy with a prefix runs `modules/services/docmost/`, a copy of Neo's `nix/services/docmost/` with every name through `plugin.name`. That copy must follow Neo's changes.

Arguments the user may give: a Docmost tag (`v0.98.0`), `docmost` or `neo` to update only one of them, `no-commit`.

Stop and report on any failure you cannot fix. Never loosen a test or a check to make it pass.

## Steps

1. **Start clean.** `git status` must be clean; `git pull --ff-only`. Uncommitted changes: ask the user what to do with them. Note the old versions:

   ```bash
   OLD_DOCMOST=$(sed -n 's|.*"github:docmost/docmost/\(v[^"]*\)".*|\1|p' modules/inputs.nix)
   OLD_NEO=$(jq -r .nodes.neo.locked.rev flake.lock)
   ```

2. **Docmost.** `nix run .#update` (or `nix run .#update -- vX.Y.Z`). It rewrites the tag, regenerates `flake.nix`, relocks `docmost`, builds `.#source` (enterprise code removed, stand-ins, patches without fuzz) and recomputes `docmost/pnpm-deps.hash`. "Already on Docmost …" is fine.

3. **If a patch does not apply** (the `.#source` build names it), rebase the series in a scratch clone (README → "When a patch no longer applies"):

   ```bash
   git clone https://github.com/docmost/docmost "$SCRATCH/docmost" && cd "$SCRATCH/docmost"
   git switch -c neo vX.Y.Z
   git am --3way "$REPO"/docmost/patches/*.patch   # resolve, git add, git am --continue
   rm "$REPO"/docmost/patches/*.patch
   git format-patch --no-signature --zero-commit vX.Y.Z..neo -o "$REPO/docmost/patches"
   ```

   Keep each patch's intent and its one concern; do not merge or split patches. A patch that applies but no longer does its job (upstream moved the code it guards) is fixed the same way: `nix run .#test` in step 7 tells. Never read or copy anything from upstream's enterprise directories (`apps/client/src/ee`, `packages/ee`, `packages/base-formula`, `apps/server/src/ee`). If `.#source` fails because new files carry the Enterprise License, remove them in `docmost/source.nix`. If the client then fails in `tsc` with `Cannot find module '…/ee/…'`, add a stand-in under `docmost/agpl/client-ee/`, written only from how the AGPL code uses the name (README → Licensing). Repeat `nix build .#source -L` and `nix run .#pnpm-hash` until both pass.

4. **Neo.** Move to the newest Neo and show what changed in its Docmost and in the plugin API:

   ```bash
   nix flake update neo
   NEW_NEO=$(jq -r .nodes.neo.locked.rev flake.lock)
   OLD=$(nix flake prefetch --json "github:madebydamo/neo/$OLD_NEO" | jq -r .storePath)
   NEW=$(nix flake archive --json 2>/dev/null | jq -r .inputs.neo.path)
   diff -ru "$OLD/nix/services/docmost" "$NEW/nix/services/docmost"
   diff -ru "$OLD/docs/PLUGIN-DEVELOPMENT.md" "$NEW/docs/PLUGIN-DEVELOPMENT.md"
   diff -ru "$OLD/nix/output/plugin-flake-module.nix" "$NEW/nix/output/plugin-flake-module.nix"
   ```

   `$OLD_NEO` = `$NEW_NEO`: nothing to port, go to step 6.

5. **Port Neo's Docmost changes** into `modules/services/docmost/`:

   - `sso.py`, `mcp.py`, `icon.png`: copy them over unchanged (`cp "$NEW"/nix/services/docmost/{sso.py,mcp.py,icon.png} modules/services/docmost/ && chmod u+w modules/services/docmost/*`). They take every name from the environment.
   - `default.nix`, `option.nix`, `swag.nix`, `skills.nix`: apply each hunk of the diff by hand, with the plugin's names. Every container, unit, timer, secret template, network, appdata path, `docker exec` target, upstream host and subdomain is `name` (`plugin.name "docmost"`) or `"${name}-<part>"`, never a `docmost…` literal. Keep the plugin's own parts: `optionalAttrs (plugin.prefix != "")`, the image built from the AGPL source (`build.mkImage` in `neo.core.images`, outside `mkIf`, and its `ref` as the container's image), `${plugin.label}` in titles, and the plugin's license, texts and `githubUrl`.
   - A new option in Neo's Docmost: add it here too. Options are API: never rename or remove one.
   - A change that touches `neo.services.docmost.containers.docmost`, the `docker-docmost` unit or the image handling: check `modules/services/docmost-agpl/default.nix` and `docmost/package.nix` (`mkImage`) as well. The image is a nix2container build declared in `neo.core.images`; never `dockerTools`, and no loader unit of our own.
   - New Neo plugin rules (the `PLUGIN-DEVELOPMENT.md` checklist diff): apply them to both services.

   After the port, list the literals that are left; every hit must be a comment, the in-container path `/run/docmost-sql-status`, the database/user name `docmost`, the service account `docmost-sso@neo.invalid`, an nginx named location, or a tag:

   ```bash
   grep -n 'docmost' modules/services/docmost/*.nix | grep -v 'name}\|plugin.name\|loader'
   ```

6. **Check.** `git add -A`, `nix fmt docmost modules` (plain `nix fmt` waits on stdin), then `nix flake check -L`. It runs:
   - `source`: Docmost's AGPL source with the patches.
   - `neo-plugin-instances`: Neo's check that names go through `plugin.name`.
   - `copies` (`modules/checks.nix`): the whole system with the plugin twice (no prefix + `dev`), SSO and MCP on. It fails when a part of either Docmost is missing or one copy reaches the other's containers.

   An evaluation error after a Neo update usually means a `lib.neo` helper or an option changed: read it in `$NEW/docs/LIB.md` or `$NEW/nix/lib/` and adapt the plugin, not the check.

7. **Test the image.** Only when Docmost or a patch changed (step 2 or 3), or `docmost/package.nix` / `source.nix` changed: `nix run .#test`. It builds Docmost and the image with Nix (long the first time), loads it and runs `tests/members.py`. All checks must pass. A test that fails because upstream changed an API is a patch to fix (step 3).

8. **On a Neo VM**, when step 5 ported changes or the user asks (`PLUGIN-DEVELOPMENT.md` → Development loop; ask the user for the path of their Neo checkout). In its `settings.toml`, add the plugin twice and switch on both Docmosts:

   ```toml
   [core.plugins.docmost-agpl]
   url = "git+file:/abs/path/to/docmost.neo"
   [core.plugins.docmost-agpl-dev]
   url = "git+file:/abs/path/to/docmost.neo"
   prefix = "dev"

   [services.docmost]
   enabled = true          # plus appSecret / dbPassword (Generate)
   [services.docmost-agpl]
   enabled = true
   [services.dev-docmost]
   enabled = true          # plus its own appSecret / dbPassword
   ```

   Then `just launch` in the Neo checkout, and for `docmost` and `dev-docmost` each:

   ```bash
   just exec 'systemctl is-active docker-<n> docker-<n>-db docker-<n>-redis docker-<n>-sso docker-<n>-mcp <n>-sso-setup'
   just exec 'docker logs swag 2>&1 | grep -i emerg'                       # empty
   curl -sk -m 20 -w '\n%{http_code}\n' https://<n>.<domain>/api/health     # 200
   curl -sk -m 20 -D - -o /dev/null https://<n>.<domain>/                   # 302 to tinyauth
   curl -sk -m 20 https://<n>.<domain>/.well-known/oauth-protected-resource/mcp   # 200 JSON
   ```

9. **Docs.** Patches changed: update the "What changes" table in `README.md`. Neo or the layout changed: update `README.md` / `AGENTS.md` where they describe it.

10. **Commit** (skip with `no-commit`). Do not raise `docmost/syntelis-version`, tag or push: that is `/release`.

    ```bash
    git add -A
    git commit -m "Update Docmost $OLD_DOCMOST -> <new>, Neo ${OLD_NEO:0:7} -> ${NEW_NEO:0:7}" \
      -m "<patches fixed, Neo Docmost changes ported, test results>"
    ```

    Follow the repository's commit attribution rules. Report: the Docmost and Neo versions before and after, which patches needed work, which Neo changes you ported, and the result of each check and test (and of the VM run, or that you skipped it).
