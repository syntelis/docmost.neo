# AGENTS.md

This repo is a **Neo plugin**: a Nix flake that adds services to a Neo homeserver (github:madebydamo/neo). Neo imports every `neoPlugin.modules.*` under `modules/` into the host, once per copy of the plugin.

## This plugin: Docmost from AGPL code only

Docmost is built with Nix from `docmost/source.nix` (upstream release from the `docmost` input, enterprise code removed, `docmost/agpl/` stand-ins, `docmost/patches/` applied). Read `README.md` first.

- **Copy without a prefix:** `docmost-agpl` (`modules/services/docmost-agpl/`) points Neo's built-in `docmost` service at that image.
- **Copy with a prefix:** `<prefix>-docmost` (`modules/services/docmost/`) is a whole Docmost of its own: Neo's `nix/services/docmost/` copied (MIT, see `NOTICE`) with every name through `plugin.name`. Both modules return nothing in the other kind of copy (`plugin.prefix`). Keep that copy in step with Neo: the `/update` skill diffs Neo's Docmost after each Neo update.

- **License:** everything here is AGPL-3.0-only. Never copy code from Docmost's enterprise directories (`apps/client/src/ee`, `packages/ee`, `packages/base-formula`, the server `ee` submodule); stand-ins are written from how AGPL code uses a name, nothing else. `source.nix` fails on any file that still carries the Enterprise License.
- **Patches:** one concern per patch in `docmost/patches/`, made with `git format-patch` against the pinned tag (README → "Change or add a patch"). They apply without fuzz.
- **Updates:** the `/update` skill. By hand: `nix run .#update` (latest stable tag, relock, `.#source`), `nix flake update neo` (then port Neo's Docmost changes), `nix flake check`, `nix run .#test` (image build + API tests on localhost). Do not hand-edit the tag elsewhere.
- **Image:** `docmost/package.nix` (`mkImage`) builds it with nix2container (Neo's pin, the `nix2container` module / perSystem argument) and both services set it on their Docmost container in `neo.core.containerImages`, inside `mkIf cfg.enabled`, so Neo sets the container's image and loads it: in the container's preStart and already during a switch, before the running Docmost stops. No loader unit of our own and never `dockerTools`; Neo refuses it.
- **Checks:** `neo-plugin-instances` only switches on services of the copy without a prefix, so it does not cover `<prefix>-docmost`; `checks.copies` (`modules/checks.nix`) does, including that each Docmost container runs and loads its own image and no loader unit is left.
- **Tests:** `tests/members.py` covers what members can see. Add a check for every behaviour a patch adds.

## Before you change anything

1. Use the `neo-plugin` skill if you have it (Claude Code: `/plugin install neo --marketplace madebydamo/neo`; this repo's `.claude/settings.json` offers it).
2. Read the docs of the Neo revision this plugin pins, not GitHub `master`:

   ```bash
   NEO=$(nix flake archive --json 2>/dev/null | jq -r .inputs.neo.path)
   ```

   `$NEO/docs/PHILOSOPHY.md` (why), `$NEO/docs/PLUGIN-DEVELOPMENT.md` (how, with the checklist), `$NEO/docs/LIB.md` (every `lib.neo` helper), `$NEO/nix/services/*` (working examples).

## Layout

| Path | Role |
|------|------|
| `flake.nix` | Generated. Do not edit; change `modules/inputs.nix` and run `nix run .#write-flake` |
| `modules/imports.nix` | Imports `inputs.neo.flakeModules.plugin` |
| `modules/services/<svc>/option.nix` | Options under `neo.services.<name>`: what the operator sets in the web UI |
| `modules/services/<svc>/default.nix` | What runs (containers, units), inside `lib.mkIf cfg.enabled` |
| `modules/services/<svc>/swag.nix` | HTTPS vhost via `lib.neo.mkSubdomainProxyConf` |
| `modules/services/<svc>/skills.nix` | Skill for Neo's assistant via `lib.neo.mkServiceSkill` |
| `modules/services/<svc>/monitoring.nix` | Metrics endpoints, a Grafana dashboard and alert rules (`neo.monitoring.apps`, `lib.neo.grafana`) |

## Rules

- Every file under `modules/` is auto-imported. Never `imports = [ ./sibling.nix ]`. `git add` new files: flakes ignore untracked ones.
- `name = plugin.name "<svc>"` for every service key, container, unit, appdata dir, subdomain, user and secret name. Titles get `${plugin.label}`.
- All state under `"${config.neo.core.volumes.appdata}/${name}"` (`mkAppdata`, directories through `neo.core.containerDirs.${name}`). Nothing in `/var/lib`.
- Secrets: `lib.neo.mkSecretOption`, passed only through `neo.core.secrets.containerEnv` / `.templates`. Never in `environment` or scripts.
- Every container listed in `mkContainerDefinitions`, which puts it on its service network (`lib.neo.docker.serviceNetwork name`; set `networks` only next to a link or `mkHostAccess`). Another service only through its public URL or `lib.neo.docker.mkLink`. No published web ports. Health/API paths called without a login go in `auth.publicPaths`.
- Every unit in `mkContainerDefinitions { extraUnits; }` or `mkSystemdUnits`; post-start config with `lib.neo.mkSetupService`.
- Metrics, dashboards and alerts go in `neo.monitoring.apps.${name}`; dashboard queries filter with `lib.neo.grafana.appSelector name`, alert rules with `alertSelector name`; exporters only on with `config.neo.monitoring.collecting`.
- Texts are for non-technical operators: `tagline`/`description` say what they get, technical facts go in `notes` or Nix comments.
- Options are API: operators have them in `settings.toml`. Add, do not rename.

## Check

```bash
nix fmt docmost modules && nix flake check   # neo-plugin-instances + copies (plain `nix fmt` waits on stdin)
```

Then run it on a Neo VM or host: `$NEO/docs/PLUGIN-DEVELOPMENT.md` → Development loop and Verify on the host.
