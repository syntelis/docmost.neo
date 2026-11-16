# Builds Docmost from ../../docmost/source.nix (AGPL code only, patches applied)
# with upstream's Dockerfile on the server, and points Neo's built-in Docmost
# service at the result.
#
# The container always runs <repo>:current. The image unit builds
# <repo>:<version>-<source hash> when it is missing, then moves :current to it
# and restarts docker-docmost. So a new release changes nothing until its build
# succeeded, a failed build leaves the previous version running (the unit shows
# failed and retries), and the switch never waits for the build (setup units
# are Type=simple).
#
# Neo's image updater still tries to pull <repo>:current; localhost/ is no
# registry, so the pull fails, the image id stays and nothing restarts.
#
# This module sets an option of the built-in docmost service, which exists once
# per machine, so it cannot run in two plugin copies: it is left out of
# neo-plugin-instances (modules/nixos.nix).
{inputs, ...}: {
  neoPlugin.modules.docmost-agpl = {
    config,
    lib,
    pkgs,
    plugin,
    ...
  }: let
    name = plugin.name "docmost-agpl";
    cfg = config.neo.services.${name};
    source = import ../../../docmost/source.nix {
      inherit pkgs;
      src = inputs.docmost;
    };
    repo = "localhost/${name}";
    # The store hash names exactly this source: release, stand-ins and patches.
    tag = "${source.version}-${builtins.substring 0 12 (builtins.baseNameOf source)}";
    image = "${repo}:${tag}";
    unit = "${name}-image";
  in {
    config = lib.mkIf cfg.enabled {
      assertions = [
        {
          assertion = config.neo.services.docmost.enabled;
          message = "neo.services.${name}: switch on Docmost (neo.services.docmost.enabled) as well; this only replaces the Docmost it runs.";
        }
      ];

      neo.services.docmost.containers.docmost = lib.mkForce "${repo}:current";

      systemd.services.${unit} = lib.neo.mkSetupService {
        inherit pkgs;
        name = unit;
        description = "Build Docmost ${source.version} from its AGPL source";
        # Started with docker-docmost (boot, switch); does not wait for it.
        attachTo = ["docmost"];
        after = ["docker.service" "network-online.target"];
        wants = ["network-online.target"];
        requires = ["docker.service"];
        path = [pkgs.docker pkgs.systemd pkgs.util-linux pkgs.gnugrep pkgs.findutils];
        retryInterval = 900;
        maxAttempts = 4;
        script = ''
          if ! docker image inspect ${image} >/dev/null 2>&1; then
            echo "Building Docmost ${source.version} as ${image}"
            docker build --pull -t ${image} ${source}
          fi

          current=$(docker image inspect -f '{{.Id}}' ${repo}:current 2>/dev/null || true)
          built=$(docker image inspect -f '{{.Id}}' ${image})
          if [ "$current" != "$built" ]; then
            docker tag ${image} ${repo}:current
            echo "Docmost now runs ${image}; restarting docker-docmost"
            systemctl reset-failed docker-docmost.service || true
            # Neo's unit lock: wait for a running restore / clear appdata / pull.
            flock -w 3600 /run/neo/locks/unit_docker-docmost.service.lock \
              systemctl restart docker-docmost.service
          fi

          # Keep :current and this build; drop older builds and old build cache.
          docker images --format '{{.Repository}}:{{.Tag}}' ${repo} \
            | grep -vx -e '${repo}:current' -e '${image}' \
            | xargs -r docker rmi >/dev/null 2>&1 || true
          docker builder prune -f --filter until=168h >/dev/null 2>&1 || true
        '';
      };
    };
  };
}
