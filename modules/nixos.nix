# Every neoPlugin.modules.* under modules/ is a NixOS module with an extra
# `plugin` argument. inputs.neo.flakeModules.plugin (imports.nix) exports them as
# neoPlugin (for Neo) and nixosModules.default (for older Neo hosts).
# A homeserver can add this plugin twice under different prefixes, so every name
# a module puts into the system goes through `plugin.name "<service>"`.
{
  lib,
  options,
  ...
}: {
  systems = ["x86_64-linux"];
  perSystem = {pkgs, ...}: {
    formatter = pkgs.alejandra;
  };
  # docmost-agpl replaces the image of Neo's built-in Docmost, which exists once
  # per machine, so only the copy without a prefix has it (copies with a prefix
  # run <prefix>-docmost instead). neo-plugin-instances would switch it on in
  # its prefixed copies, where it does not exist. checks.copies
  # (modules/checks.nix) covers both kinds of copies instead.
  neoPlugin = lib.optionalAttrs (options.neoPlugin ? checkExclude) {
    checkExclude = ["docmost-agpl" "docmost-agpl-option"];
  };
}
