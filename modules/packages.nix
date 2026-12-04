# Developer outputs:
#   nix build .#source   Docmost's AGPL source with the patches applied (fast:
#                        the test that every patch still applies). Also a check.
#   nix build .#docmost  Docmost built from .#source (what the image runs).
#   nix build .#image    The OCI image (a nix2container manifest; copy it into
#                        Docker with `nix run .#image.copyToDockerDaemon`).
#   nix run .#update     Move to the latest stable Docmost release (or
#                        `-- vX.Y.Z`), relock and build .#source.
#   nix run .#test       Build the image from .#source with upstream's
#                        Dockerfile and run the API tests against it on
#                        localhost (Docker; Postgres and Redis containers).
{inputs, ...}: {
  perSystem = {
    pkgs,
    nix2container,
    ...
  }: let
    build = import ../docmost/package.nix {
      inherit pkgs;
      src = inputs.docmost;
    };
    inherit (build) source;
    image = build.mkImage {
      inherit nix2container;
      name = "docmost-agpl";
    };
  in {
    packages = {
      inherit source image;
      inherit (build) docmost;
      pnpm-deps = build.docmost.pnpmDeps;
    };
    checks.source = source;

    apps.update.program = pkgs.writeShellApplication {
      name = "docmost-update";
      runtimeInputs = with pkgs; [curl jq gnused git nix];
      text = ''
        root=$(git rev-parse --show-toplevel)
        cd "$root"
        inputs=modules/inputs.nix
        current=$(sed -n 's|.*"github:docmost/docmost/\(v[^"]*\)".*|\1|p' "$inputs")
        if [ $# -gt 0 ]; then
          target=$1
        else
          # releases/latest skips drafts and pre-releases.
          target=$(curl -fsSL https://api.github.com/repos/docmost/docmost/releases/latest | jq -r .tag_name)
        fi
        case "$target" in
          v[0-9]*) ;;
          *) echo "no Docmost release found (got '$target')" >&2; exit 1 ;;
        esac
        if [ "$target" = "$current" ]; then
          echo "Already on Docmost $current."
        else
          echo "Docmost $current -> $target"
          sed -i "s|github:docmost/docmost/$current|github:docmost/docmost/$target|" "$inputs"
          nix run .#write-flake
        fi
        nix flake update docmost
        if ! nix build .#source --no-link -L; then
          echo >&2
          echo "The source for Docmost $target does not build (see above): a patch no" >&2
          echo "longer applies or new enterprise code appeared. See 'Updating Docmost'" >&2
          echo "in README.md." >&2
          exit 1
        fi
        echo
        echo "Docmost $target: enterprise code removed, all patches apply."
        nix run .#pnpm-hash
        echo "Next: nix run .#test (full build + API tests), then commit and push."
      '';
    };

    # Recomputes docmost/pnpm-deps.hash (the npm packages of pnpm-lock.yaml).
    apps.pnpm-hash.program = pkgs.writeShellApplication {
      name = "docmost-pnpm-hash";
      runtimeInputs = with pkgs; [git nix gnugrep coreutils];
      text = ''
        cd "$(git rev-parse --show-toplevel)"
        file=docmost/pnpm-deps.hash
        old=$(cat "$file")
        # --rebuild always fetches and compares. Without it a stale hash whose
        # store path is still here from an earlier build looks correct, and only
        # a host with a cold store finds it out (card #189: the hash of pnpm 11
        # stayed when the build moved to pnpm 12).
        if log=$(nix build --rebuild .#pnpm-deps --no-link -L 2>&1); then
          echo "pnpm dependencies unchanged ($old)."
          exit 0
        fi
        got=$(grep -o 'got: *sha256-[A-Za-z0-9+/=]*' <<<"$log" | grep -o 'sha256-.*' | head -1 || true)
        if [ -z "$got" ]; then
          echo "$log" >&2
          echo "Fetching the pnpm dependencies failed (see above)." >&2
          exit 1
        fi
        echo "$got" > "$file"
        echo "pnpm dependencies: $old -> $got"
      '';
    };

    # Builds the image with Nix (.#image), loads it and runs the API tests.
    apps.test.program = pkgs.writeShellApplication {
      name = "docmost-test";
      runtimeInputs = with pkgs; [docker curl python3];
      text = ''
        export TEST_PORT=''${TEST_PORT:-3999}
        export TEST_PREFIX=docmost-agpl-test
        export TEST_VERSION=${pkgs.lib.escapeShellArg source.version}
        image=${image.imageName}:${image.imageTag}
        echo "Loading $image (Docmost ${source.version})"
        ${pkgs.lib.getExe image.copyToDockerDaemon}
        exec python3 -I ${../tests/members.py} "$image"
      '';
    };
  };
}
