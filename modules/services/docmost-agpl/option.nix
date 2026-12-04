# Options of the AGPL Docmost build. The service has no container of its own:
# it builds the image that Neo's built-in Docmost service then runs. Only the
# copy of the plugin without a prefix has it (see default.nix); a copy with a
# prefix has <prefix>-docmost (../docmost) instead.
{...}: {
  neoPlugin.modules.docmost-agpl-option = {
    config,
    lib,
    plugin,
    ...
  }:
    with lib; let
      name = plugin.name "docmost-agpl";
    in
      optionalAttrs (plugin.prefix == "") {
        options.neo.services.${name} = mkOption {
          type = types.submodule {
            options =
              {
                enabled = lib.neo.mkEnableOption "Run Docmost from its open-source code only, so members see only the people of their own spaces" {rank = 0;};
              }
              # No unit of its own: Neo loads the image in the preStart of the
              # Docmost container that runs it (neo.core.containerImages).
              // lib.neo.mkSystemdUnits []
              // lib.neo.mkServiceMeta {
                category = "Files";
                icon = ./icon.png;
                tagline = "Docmost built from its open-source code only";
                description = ''
                  Runs your Docmost wiki from Docmost's open-source code alone, with a few changes on top.
                  Members no longer see everyone on the server: only the people and groups of the spaces they are in.
                '';
                notes = ''
                  Needs Docmost switched on: this replaces the version of Docmost it runs, everything else (sign-in, spaces, data) stays.
                  Docmost is built from the release this plugin pins while the server prepares an update, which takes a few minutes the first time. If that build fails, the update stops and the current version keeps running.
                  Paid Docmost features are not included. Everyone in the "Everyone" group shares General, so remove "Everyone" from General if members should not see each other there.
                  The Docmost image field in Docmost's advanced settings is ignored while this is on.
                '';
                license = {
                  spdx = "AGPL-3.0-only";
                  url = "https://www.gnu.org/licenses/agpl-3.0.html";
                };
                projectUrl = "https://docmost.com/docs";
                githubUrl = "https://github.com/syntelis/docmost.neo";
                releaseUrl = "https://github.com/docmost/docmost/releases";
              };
          };
          default = {};
          description = "Docmost built from its open-source code";
        };
      };
}
