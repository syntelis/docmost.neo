# Developer outputs:
#   nix build .#source   Docmost's AGPL source with the patches applied (fast:
#                        the test that every patch still applies). Also a check.
#   nix run .#update     Move to the latest stable Docmost release (or
#                        `-- vX.Y.Z`), relock and build .#source.
#   nix run .#test       Build the image from .#source with upstream's
#                        Dockerfile and run the API tests against it on
#                        localhost (Docker; Postgres and Redis containers).
{inputs, ...}: {
  perSystem = {pkgs, ...}: let
    source = import ../docmost/source.nix {
      inherit pkgs;
      src = inputs.docmost;
    };
  in {
    packages.source = source;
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
        echo "Next: nix run .#test (full build + API tests), then commit and push."
      '';
    };

    apps.test.program = pkgs.writeShellApplication {
      name = "docmost-test";
      runtimeInputs = with pkgs; [docker curl python3];
      text = ''
        export TEST_PORT=''${TEST_PORT:-3999}
        export TEST_PREFIX=docmost-agpl-test
        image=localhost/$TEST_PREFIX:${source.version}
        echo "Building $image from ${source}"
        docker build --pull -t "$image" ${source}
        exec python3 -I ${../tests/members.py} "$image"
      '';
    };
  };
}
