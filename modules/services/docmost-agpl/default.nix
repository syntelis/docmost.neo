# Builds Docmost from ../../docmost/source.nix (AGPL code only, patches applied)
# with Nix (../../docmost/package.nix) and points Neo's built-in Docmost service
# at that image. The image is declared in neo.core.images, so Neo loads it: in
# the container's preStart (one lock per image, the older tags removed
# afterwards) and already during a switch, before the running Docmost stops.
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
      config = lib.mkMerge [
        # Outside mkIf: the container option reads the ref also while the
        # service is off. An image no container runs is never built or copied.
        {
          neo.core.images.${name}.image = build.mkImage {inherit name nix2container;};
        }

        (lib.mkIf cfg.enabled {
          assertions = [
            {
              assertion = config.neo.services.docmost.enabled;
              message = "neo.services.${name}: switch on Docmost (neo.services.docmost.enabled) as well; this only replaces the Docmost it runs.";
            }
          ];

          neo.services.docmost.containers.docmost = lib.mkForce config.neo.core.images.${name}.ref;
        })
      ];
    };
}
