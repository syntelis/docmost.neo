# Builds Docmost from ../../docmost/source.nix (AGPL code only, patches applied)
# with Nix (../../docmost/package.nix) and points Neo's built-in Docmost service
# at that image.
#
# The image is part of the system closure, so it is compiled when the system is
# built (neo build / nixos-rebuild build), never at activation; a build failure
# stops the update before anything changes. The image unit only loads the
# finished image into Docker (under <name>:<nix hash>) before docker-docmost
# starts, and removes this copy's older images.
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
    build = import ../../../docmost/package.nix {
      inherit pkgs;
      src = inputs.docmost;
    };
    stream = build.mkImage name;
    tag = builtins.unsafeDiscardStringContext stream.imageTag;
    image = "${name}:${tag}";
    unit = "${name}-image";
  in {
    config = lib.mkIf cfg.enabled {
      assertions = [
        {
          assertion = config.neo.services.docmost.enabled;
          message = "neo.services.${name}: switch on Docmost (neo.services.docmost.enabled) as well; this only replaces the Docmost it runs.";
        }
      ];

      neo.services.docmost.containers.docmost = lib.mkForce image;

      systemd.services.${unit} = {
        description = "Load Docmost ${build.version} (built from its AGPL source)";
        after = ["docker.service"];
        requires = ["docker.service"];
        before = ["docker-docmost.service"];
        requiredBy = ["docker-docmost.service"];
        path = [pkgs.docker pkgs.gnugrep pkgs.findutils];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          if ! docker image inspect ${image} >/dev/null 2>&1; then
            ${stream} | docker load
          fi
          # Drop this copy's superseded builds. One still used by the running
          # container is refused here and removed on the next run.
          docker image ls ${name} --format '{{.Repository}}:{{.Tag}}' \
            | grep -vxF ${image} \
            | xargs -r docker rmi >/dev/null 2>&1 || true
          # Images of the former on-server build (localhost/<name>:*).
          docker image ls localhost/${name} --format '{{.Repository}}:{{.Tag}}' \
            | xargs -r docker rmi >/dev/null 2>&1 || true
        '';
      };
      systemd.services.docker-docmost = {
        after = ["${unit}.service"];
        requires = ["${unit}.service"];
      };
    };
  };
}
