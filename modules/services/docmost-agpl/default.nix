# Builds Docmost from ../../docmost/source.nix (AGPL code only, patches applied)
# with Nix (../../docmost/package.nix) and points Neo's built-in Docmost service
# at that image (loaded by ../../docmost/image-unit.nix).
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
    ...
  }: let
    name = plugin.name "docmost-agpl";
    cfg = config.neo.services.${name};
    loader = import ../../../docmost/image-unit.nix {
      inherit pkgs;
      src = inputs.docmost;
      repo = name;
      container = "docmost";
    };
  in
    lib.optionalAttrs (plugin.prefix == "") {
      config = lib.mkIf cfg.enabled {
        assertions = [
          {
            assertion = config.neo.services.docmost.enabled;
            message = "neo.services.${name}: switch on Docmost (neo.services.docmost.enabled) as well; this only replaces the Docmost it runs.";
          }
        ];

        neo.services.docmost.containers.docmost = lib.mkForce loader.image;

        inherit (loader) systemd;
      };
    };
}
