# The Nix-built Docmost image and the oneshot unit that loads it into Docker,
# shared by both Neo modules (modules/services/docmost-agpl and
# modules/services/docmost).
#
# The image is part of the system closure, so it is compiled when the system is
# built (neo build / nixos-rebuild build), never at activation; a build failure
# stops the update before anything changes. The unit only loads the finished
# image as <repo>:<nix hash> before <container> starts, and removes this copy's
# older images.
{
  pkgs,
  src,
  # Image name; the plugin copy's own (plugin.name "docmost-agpl"), so copies
  # never remove each other's images.
  repo,
  # The container that runs the image (docker-<container>.service).
  container,
}: let
  build = import ./package.nix {inherit pkgs src;};
  stream = build.mkImage repo;
  tag = builtins.unsafeDiscardStringContext stream.imageTag;
  image = "${repo}:${tag}";
  unit = "${repo}-image";
in {
  inherit image unit;
  inherit (build) version;

  systemd.services = {
    ${unit} = {
      description = "Load Docmost ${build.version} (built from its AGPL source)";
      after = ["docker.service"];
      requires = ["docker.service"];
      before = ["docker-${container}.service"];
      requiredBy = ["docker-${container}.service"];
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
        docker image ls ${repo} --format '{{.Repository}}:{{.Tag}}' \
          | grep -vxF ${image} \
          | xargs -r docker rmi >/dev/null 2>&1 || true
        # Images of the former on-server build (localhost/<repo>:*).
        docker image ls localhost/${repo} --format '{{.Repository}}:{{.Tag}}' \
          | xargs -r docker rmi >/dev/null 2>&1 || true
      '';
    };
    "docker-${container}" = {
      after = ["${unit}.service"];
      requires = ["${unit}.service"];
    };
  };
}
