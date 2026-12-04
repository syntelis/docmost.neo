# Builds Docmost from ../../docmost/source.nix (AGPL code only, patches applied)
# with Nix (../../docmost/package.nix) and points Neo's built-in Docmost service
# at that image. The image is set on the docmost container in
# neo.core.containerImages, so Neo loads it: in the container's preStart (one
# lock per image, the older tags removed after the switch) and already during a
# switch, before the running Docmost stops.
# There is no loader unit of our own any more; the old one could miss a new
# image during a switch (card #132).
#
# The image is part of the system closure, so it is compiled when the system is
# built (neo build / nixos-rebuild build), never at activation; a build failure
# stops the update before anything changes.
#
# This sets an option of the built-in docmost service, which exists once per
# machine, so only the copy of the plugin without a prefix has it. A copy with a
# prefix runs its own Docmost instead (../docmost). The module is left out of
# neo-plugin-instances (modules/nixos.nix).
{inputs, ...}: {
  neoPlugin.modules.docmost-agpl = {
    config,
    lib,
    pkgs,
    plugin,
    nix2container,
    ...
  }: let
    name = plugin.name "docmost-agpl";
    cfg = config.neo.services.${name};
    build = import ../../../docmost/package.nix {
      inherit pkgs;
      src = inputs.docmost;
    };
  in
    lib.optionalAttrs (plugin.prefix == "") {
      config = lib.mkIf cfg.enabled (let
        image = build.mkImage {inherit name nix2container;};
      in {
        assertions = [
          {
            assertion = config.neo.services.docmost.enabled;
            message = "neo.services.${name}: switch on Docmost (neo.services.docmost.enabled) as well; this only replaces the Docmost it runs.";
          }
        ];

        neo.core.containerImages.docmost = image;
        # Neo sets the container's image to "<name>:<tag>" from the line above;
        # Neo's Docmost sets it from this setting, so it must be the same string
        # (it also shows in Docmost's advanced settings).
        neo.services.docmost.containers.docmost = lib.mkForce (builtins.unsafeDiscardStringContext "${image.imageName}:${image.imageTag}");
      });
    };
}
