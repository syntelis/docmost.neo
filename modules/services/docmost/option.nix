# Options of <prefix>-docmost, the Docmost of a copy of this plugin with a prefix
# (see default.nix). Copied from Neo's built-in Docmost options (MIT, see NOTICE)
# with every name through plugin.name; the copy without a prefix has none.
#
# Docmost (open-source collaborative wiki / Notion alternative) service options.
# Production layout: app + Postgres + Redis. UI behind tinyauth; /api/health for probes.
# With sso (default) the docmost-sso bridge signs tinyauth users into Docmost;
# with mcp (default) docmost-mcp serves /mcp with OAuth sign-in through tinyauth.
{inputs, ...}: {
  neoPlugin.modules.docmost-stack-option = {
    config,
    lib,
    pkgs,
    plugin,
    ...
  }:
    with lib;
    with {inherit (lib.neo) mkOption mkEnableOption;}; let
      name = plugin.name "docmost";
      # Must match default.nix.
      loader = import ../../../docmost/image-unit.nix {
        inherit pkgs;
        src = inputs.docmost;
        repo = plugin.name "docmost-agpl";
        container = name;
      };
      ssoGroup = lib.neo.ui.mkGroup {
        id = "sso";
        label = "Single sign-on";
        description = "Sign tinyauth users into Docmost; admin role by user or group";
        icon = lib.neo.ui.icons.key;
        rank = 50;
      };
      tinyauthCfg = config.neo.services.tinyauth;
      docmostCfg = config.neo.services.${name};
      ssoActive = docmostCfg.sso && docmostCfg.auth.enabled && tinyauthCfg.enabled;
      mcpActive = ssoActive && docmostCfg.mcp;
    in
      optionalAttrs (plugin.prefix != "") {
        options.neo.services.${name} = mkOption {
          type = types.submodule {
            options =
              {
                enabled = mkEnableOption "A second shared wiki${plugin.label}, built from Docmost's open-source code only" {rank = 0;};
                port = mkOption {
                  type = types.port;
                  internal = true;
                  default = 3000;
                  description = "Internal port Docmost listens on (container port 3000)";
                };
                # APP_SECRET (32+ chars) for signing and encryption; Docmost refuses to
                # start with the image's placeholder. Changing it invalidates sessions
                # and re-keys the SSO passwords.
                appSecret = lib.neo.mkSecretOption {
                  type = types.nullOr types.str;
                  default = null;
                  rank = 10;
                  description = "Secret Docmost uses to keep you signed in. Press Generate once and keep it: changing it signs everyone out.";
                  helper = lib.neo.helpers.randomToken;
                  ui = lib.neo.ui.mkUi {label = "App secret";};
                };
                # POSTGRES_PASSWORD / DATABASE_URL of the internal Postgres container.
                dbPassword = lib.neo.mkSecretOption {
                  type = types.nullOr types.str;
                  default = null;
                  rank = 20;
                  description = "Password for Docmost's own database. Press Generate before the first start and keep it: changing it later cuts Docmost off from its data.";
                  helper = lib.neo.helpers.randomToken;
                  ui = lib.neo.ui.mkUi {label = "Database password";};
                };
                sso = mkOption {
                  type = types.bool;
                  default = true;
                  rank = 30;
                  description = ''
                    Sign tinyauth users straight into Docmost (no second login). Accounts are created on
                    first visit and join the "Everyone" group, so they can edit every space that group belongs to.
                    Docmost's own password, invite and setup pages are disabled. Needs tinyauth.
                  '';
                  ui = lib.neo.ui.mkUi {
                    group = ssoGroup;
                    summary = true;
                  };
                };
                admins = mkOption {
                  type = types.listOf types.str;
                  default = [];
                  rank = 31;
                  description = ''
                    Usernames or emails that become Docmost admins when they sign in. Admins can manage every space, including renaming it and choosing who has access.
                    With this and Admin groups both empty, the first person to sign in becomes admin and you manage roles in Docmost; otherwise everyone else is a regular member.
                  '';
                  ui = lib.neo.ui.mkUi {
                    group = ssoGroup;
                    visibleWhen = "sso";
                  };
                };
                adminGroups = mkOption {
                  type = types.listOf types.str;
                  default = [];
                  rank = 32;
                  # Matched against the OAuth groups tinyauth passes on (oauthGroups).
                  description = ''
                    Sign-in groups whose members become Docmost admins.
                    For Microsoft Entra, use the group's display name or object ID.
                  '';
                  ui = lib.neo.ui.mkUi {
                    group = ssoGroup;
                    visibleWhen = "sso";
                    label = "Admin groups";
                  };
                };
                # Matched exactly against the groups tinyauth passes on (Remote-Groups).
                syncGroups = mkOption {
                  type = types.listOf types.str;
                  default = [];
                  rank = 33;
                  description = ''
                    Sign-in groups to copy into Docmost, so you can share a space with one of them. Each group is created with the same name, and its members join when they sign in, as normal members.
                    This only ever adds: leaving a group at your provider keeps them in the Docmost group until you remove them there. For Microsoft Entra, use the group's display name.
                  '';
                  ui = lib.neo.ui.mkUi {
                    group = ssoGroup;
                    visibleWhen = "sso";
                    label = "Groups to copy";
                  };
                };
                mcp = mkOption {
                  type = types.bool;
                  default = true;
                  rank = 40;
                  # Served at https://<subdomain>.<domain>/mcp; OAuth sign-in goes through tinyauth.
                  description = ''
                    Lets AI apps (Claude, Cursor, …) search, read and edit your pages as you.
                    Add the Docmost address followed by /mcp in the app, then sign in and approve it in the browser. Needs single sign-on.
                  '';
                  ui = lib.neo.ui.mkUi {
                    group = lib.neo.ui.groups.assistant;
                    label = "MCP server";
                    summary = true;
                  };
                };
              }
              // lib.neo.mkReverseProxyOptions {
                subdomain = name;
                auth.publicPaths = [
                  # Health probe for smoke tests and monitors (no session cookie).
                  "^/api/health$"
                ];
              }
              // lib.neo.mkContainerDefinitions {
                # Built from Docmost's AGPL source and loaded by ${loader.unit}.
                ${name} = loader.image;
                "${name}-db" = "postgres:18";
                "${name}-redis" = "redis:8-alpine";
                # Tinyauth sign-in bridge (sso.py); only run while sso is active.
                "${name}-sso" = "python:3.13-alpine";
                # MCP server with tinyauth OAuth (mcp.py); only run while mcp is active.
                "${name}-mcp" = "python:3.13-alpine";
              }
              // {
                systemdUnits = mkOption {
                  type = types.listOf types.str;
                  default =
                    [loader.unit "docker-${name}" "docker-${name}-db" "docker-${name}-redis"]
                    ++ optionals ssoActive ["docker-${name}-sso" "${name}-sso-setup" "${name}-space-admins"]
                    ++ optionals mcpActive ["docker-${name}-mcp"];
                  internal = true;
                  description = "Systemd units of Docmost (and the unit that loads its image) and, with tinyauth SSO, its sign-in bridge, space admin sync and MCP server.";
                };
              }
              // lib.neo.mkSystemdTimers (optionals ssoActive ["${name}-space-admins"])
              // lib.neo.mkAppdata "${config.neo.core.volumes.appdata}/${name}"
              // lib.neo.mkServiceMeta {
                ownLogin = "Docmost${plugin.label} accounts";
                category = "Files";
                license = {
                  spdx = "AGPL-3.0-only";
                  url = "https://www.gnu.org/licenses/agpl-3.0.html";
                };
                icon = ./icon.png;
                tagline = "A second shared wiki${plugin.label}, built from Docmost's open-source code";
                description = ''
                  A Docmost wiki of its own, next to your main one: own address, own pages, own people.
                  Write and organise pages together; several people can edit the same page at the same time, and everything is searchable.
                  It runs Docmost's open-source code alone: members see only the people and groups of the spaces they are in.
                '';
                notes = ''
                  Runs the same setup as Neo's own Docmost (the app, Postgres for workspace data and Redis for queues and sessions, single sign-on, MCP), with Docmost built from the release this plugin pins while the server prepares an update. That takes a few minutes the first time; if the build fails, the update stops and the current version keeps running.
                  Paid Docmost features are not included.
                  Neo sets APP_URL to the public HTTPS address. The health endpoint skips tinyauth; the UI stays behind it.
                  With single sign-on, workspace admins become admins of every space within about a minute, and lose that when they stop being workspace admins.
                  To give someone only one space: allow them just Docmost in tinyauth, remove "Everyone" from General after adding your own people to it, then add them to that space, directly after they signed in once, or through a group from Groups to copy.
                  Role and group membership are copied at sign-in. With single sign-on a Docmost session lasts 5 days, after which tinyauth signs people back in, usually without asking, so someone who is already signed in joins a new group within 5 days, or right away after signing out and back in.
                  If Neo can no longer update Docmost's database, usually after a Docmost update, new sign-ins are blocked with a message until that is fixed. People already signed in stay signed in.
                '';
                replaces = ["Notion" "Confluence"];
                privacy = ["notes"];
                projectUrl = "https://docmost.com/docs";
                githubUrl = "https://github.com/syntelis/docmost.neo";
                releaseUrl = "https://github.com/docmost/docmost/releases";
              }
              // lib.neo.mkSkillOptions {};
          };
          default = {};
          description = "Docmost${plugin.label} service configuration";
        };
      };
}
