# checks.<system>.copies: Neo with this plugin twice, once without a prefix
# (Neo's own Docmost, running the AGPL image) and once with the prefix "dev"
# (dev-docmost, a Docmost of its own), with single sign-on and MCP on. It also
# checks that Neo loads both images (neo.core.containerImages, no loader unit).
#
# neo-plugin-instances cannot cover dev-docmost: it only switches on the
# services the copy without a prefix has. This check evaluates the whole system
# (every assertion, unit and container) and fails when a name of one copy shows
# up in the other or a part of either Docmost is missing. It instantiates the
# system derivation but builds nothing.
{
  inputs,
  self,
  lib,
  ...
}: {
  perSystem = {pkgs, ...}: let
    neo = inputs.neo;
    system =
      (inputs.nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs.lib = neo.lib;
        modules = [
          neo.nixosModules.default
          neo.nixosModules.base
          (self.neoPlugin.module {id = "main";})
          (self.neoPlugin.module {
            id = "dev";
            prefix = "dev";
          })
          {
            fileSystems."/" = {
              device = "none";
              fsType = "tmpfs";
            };
            neo.services = {
              swag = {
                enabled = true;
                domain = "example.org";
                email = "admin@example.org";
              };
              tinyauth = {
                enabled = true;
                # bcrypt of "test"; never used, the system is only evaluated.
                users = ["test:$2a$10$UdLYoJ5lgPsC0RKqYH/jMua7zWMmlu/ZFyJFX/H/KJqIeyLLRtJr2"];
              };
              docmost = {
                enabled = true;
                appSecret = "check-only-secret-of-the-main-docmost-0001";
                dbPassword = "check-only-main";
              };
              docmost-agpl.enabled = true;
              dev-docmost = {
                enabled = true;
                appSecret = "check-only-secret-of-the-dev-docmost-00001";
                dbPassword = "check-only-dev";
              };
            };
          }
        ];
      }).config;

    images = lib.mapAttrs (_: c: c.image) system.virtualisation.oci-containers.containers;
    units = lib.attrNames system.systemd.services;
    dev = system.neo.services.dev-docmost;
    devProxy = dev.proxyConf;

    expect = [
      # The copy without a prefix: Neo's Docmost on the image of this plugin.
      {
        ok = lib.hasPrefix "docmost-agpl:" images.docmost;
        what = "docmost runs ${images.docmost}, not docmost-agpl:<hash>";
      }
      # Neo loads the image, so there is no loader unit; the image is declared
      # and the preStart of the container that runs it loads it.
      {
        ok = lib.all (u: !(lib.hasSuffix "-image" u)) units;
        what = "a loader unit is left: ${toString (lib.filter (lib.hasSuffix "-image") units)}";
      }
      {
        ok =
          lib.attrNames system.neo.core.containerImages
          == ["dev-docmost" "docmost"]
          && system.neo.core.containerImages.docmost.imageName == "docmost-agpl"
          && system.neo.core.containerImages.dev-docmost.imageName == "dev-docmost-agpl";
        what = "neo.core.containerImages has ${toString (lib.mapAttrsToList (c: i: "${c}=${i.imageName}") system.neo.core.containerImages)}, not docmost=docmost-agpl and dev-docmost=dev-docmost-agpl";
      }
      {
        ok = lib.all (c: images.${c} == "${system.neo.core.containerImages.${c}.imageName}:${system.neo.core.containerImages.${c}.imageTag}") ["docmost" "dev-docmost"];
        what = "a Docmost container does not run the tag of its image";
      }
      {
        ok = lib.all (c: lib.hasInfix "/bin/neo-image-load ${lib.replaceStrings [":"] [" "] images.${c}} " system.systemd.services."docker-${c}".preStart) ["docmost" "dev-docmost"];
        what = "a Docmost container does not load its image in its preStart";
      }
      {
        ok = !(system.neo.services.dev-docmost.containers ? dev-docmost);
        what = "dev-docmost has an image setting for its Nix-built container";
      }
      {
        ok = lib.all (c: system.virtualisation.oci-containers.containers.${c}.pull == "never") ["docmost" "dev-docmost"];
        what = "a Docmost container may pull its Nix-built image";
      }
      {
        ok = system.warnings == [];
        what = "the system warns: ${toString system.warnings}";
      }
      # The copy with a prefix: a whole Docmost under dev-*.
      {
        ok = lib.hasPrefix "dev-docmost-agpl:" (images.dev-docmost or "");
        what = "dev-docmost runs ${images.dev-docmost or "nothing"}, not dev-docmost-agpl:<hash>";
      }
      {
        ok = lib.all (c: images ? ${c}) ["dev-docmost-db" "dev-docmost-redis" "dev-docmost-sso" "dev-docmost-mcp"];
        what = "dev-docmost sidecars missing: ${toString (lib.attrNames images)}";
      }
      {
        ok = lib.all (u: lib.elem u units) (dev.systemdUnits ++ ["dev-docmost-sso-setup" "dev-docmost-space-admins"]);
        what = "dev-docmost units missing: ${toString (lib.subtractLists units dev.systemdUnits)}";
      }
      {
        ok = system.systemd.timers ? dev-docmost-space-admins;
        what = "dev-docmost-space-admins timer missing";
      }
      {
        ok = dev.subdomain == "dev-docmost";
        what = "dev-docmost subdomain is ${dev.subdomain}";
      }
      {
        ok = !(system.neo.services ? dev-docmost-agpl);
        what = "the dev copy must not have dev-docmost-agpl (it would replace Neo's Docmost a second time)";
      }
      # The dev vhost talks only to dev-* containers.
      {
        ok =
          lib.hasInfix "server_name dev-docmost." devProxy
          && lib.hasInfix "set $upstream_app dev-docmost;" devProxy
          && lib.hasInfix "set $upstream_app dev-docmost-sso;" devProxy
          && lib.hasInfix "set $upstream_app dev-docmost-mcp;" devProxy
          && builtins.match ".*upstream_app docmost[-;].*" (lib.replaceStrings ["\n"] [" "] devProxy) == null;
        what = "dev-docmost vhost does not point at the dev-docmost containers";
      }
      # Nothing of the dev copy reaches the main Docmost's containers.
      {
        ok = lib.all (c: let
          env = lib.concatStringsSep " " (lib.attrValues system.virtualisation.oci-containers.containers.${c}.environment);
        in
          !(lib.hasInfix "://docmost:" env || lib.hasInfix "://docmost-" env))
        ["dev-docmost" "dev-docmost-sso" "dev-docmost-mcp"];
        what = "a dev-docmost container points at the main Docmost";
      }
    ];
    failed = map (e: e.what) (lib.filter (e: !e.ok) expect);
    # Forces every assertion and every unit, script and container definition.
    toplevel = system.system.build.toplevel.drvPath;
  in {
    checks.copies =
      if failed == []
      then
        pkgs.runCommand "docmost-copies" {} ''
          # ${builtins.unsafeDiscardStringContext toplevel}
          touch $out
        ''
      else throw "checks.copies:\n${lib.concatStringsSep "\n" failed}";
  };
}
