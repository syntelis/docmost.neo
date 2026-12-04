# Docmost built from ./source.nix with Nix, and the OCI image Neo runs.
#
# This replaces `docker build` with upstream's Dockerfile: the same steps
# (`pnpm install`, `pnpm build`, a production-only install of the server), done
# by Nix. So the build happens when the system is built (nix build, nixos-rebuild
# build, neo build), offline from the pnpm store below; activation only loads a
# finished image.
#
# The npm packages come from a fixed-output derivation whose hash is in
# ./pnpm-deps.hash. It changes when upstream changes pnpm-lock.yaml (or a patch
# does); `nix run .#update` rewrites it.
{
  pkgs,
  src,
}: let
  inherit (pkgs) lib;
  source = import ./source.nix {inherit pkgs src;};
  inherit (source) version;
  # Upstream's image uses Node 26, which nixpkgs' binary cache does not carry;
  # Node 24 (LTS) is cached, so nothing here compiles Node.
  nodejs = pkgs.nodejs_24;
  # pnpm 12, the major upstream pins in package.json. Docmost's patches of its
  # own npm dependencies (patches/, patchedDependencies) have carried hunks
  # without context lines since v0.98.1; pnpm 11 puts such a hunk one line too
  # late, which leaves a broken @tiptap/y-tiptap and fails the client bundle
  # with "A 'return' statement can only be used within a function body".
  pnpm = pkgs.pnpm_12;

  pnpmDeps = pkgs.fetchPnpmDeps {
    pname = "docmost-agpl";
    inherit version pnpm;
    src = source;
    fetcherVersion = 5;
    hash = lib.trim (builtins.readFile ./pnpm-deps.hash);
  };

  docmost = pkgs.stdenv.mkDerivation {
    pname = "docmost-agpl";
    inherit version pnpmDeps;
    src = source;

    nativeBuildInputs = [
      nodejs
      pnpm
      pkgs.pnpmConfigHook
      pkgs.python3 # node-gyp (bcrypt)
      pkgs.makeWrapper
    ];

    env = {
      NX_DAEMON = "false";
      NX_NO_CLOUD = "true";
      NX_SKIP_NX_CACHE = "true";
      NX_TUI = "false";
      CI = "true";
      # pnpm 11 would fetch the pnpm version in packageManager; ours is close enough.
      pnpm_config_pm_on_fail = "ignore";
      # node-gyp builds bcrypt against these headers instead of downloading them.
      npm_config_nodedir = "${nodejs}";
    };

    buildPhase = ''
      runHook preBuild
      # pnpmConfigHook installs with --ignore-scripts. Of upstream's allowBuilds
      # only bcrypt needs its install script: the others ship prebuilt binaries
      # (esbuild, swc, nx, unrs-resolver, msgpackr-extract) or only print (core-js).
      pnpm rebuild bcrypt
      pnpm build
      runHook postBuild
    '';

    # The layout of upstream's image under $out: built apps and packages, then a
    # production-only install of everything but the (bundled) client.
    installPhase = ''
      runHook preInstall
      mkdir -p $out/apps/server $out/apps/client $out/packages/editor-ext $out/packages/base-formula
      cp -r apps/server/dist apps/server/package.json $out/apps/server/
      cp -r apps/client/dist apps/client/package.json $out/apps/client/
      cp -r packages/editor-ext/dist packages/editor-ext/package.json $out/packages/editor-ext/
      cp -r packages/base-formula/dist packages/base-formula/package.json $out/packages/base-formula/
      cp -r package.json pnpm-lock.yaml pnpm-workspace.yaml patches $out/

      pushd $out
      pnpm install --offline --frozen-lockfile --ignore-scripts --prod --filter '!./apps/client'
      pnpm rebuild bcrypt
      popd

      # pnpm leaves its metadata and a cache next to the modules.
      rm -rf $out/node_modules/.cache $out/node_modules/.pnpm/node_modules/.cache
      runHook postInstall
    '';

    # Keep the server's node_modules self-contained; do not strip .node files.
    dontStrip = true;
    passthru = {inherit source pnpmDeps;};
    meta.license = lib.licenses.agpl3Only;
  };

  # The image root has upstream's layout: Docmost in /app, run from
  # /app/apps/server (it resolves its storage as <cwd>/../../data/storage, the
  # volume). /app is a real copy, without node_modules, because Docmost writes
  # into it at startup (apps/client/dist/index.html gets the runtime config).
  # The node_modules directories (the bulk) are symlinks into the store.
  imageRoot = pkgs.symlinkJoin {
    name = "docmost-agpl-image-root";
    paths = [
      pkgs.dockerTools.caCertificates
      (pkgs.dockerTools.fakeNss.override {
        extraPasswdLines = ["node:x:1000:1000::/home/node:/bin/false"];
        extraGroupLines = ["node:x:1000:"];
      })
    ];
    postBuild = ''
      cd $out
      mkdir -p app/data/storage home/node tmp
      ${pkgs.gnutar}/bin/tar -C ${docmost} --exclude=node_modules -cf - . | ${pkgs.gnutar}/bin/tar -C app -xf -
      # The copy keeps the store's read-only directories; the symlinks below go
      # into them, and Docmost writes into /app at startup (`perms` gives the
      # files u+w in the image, which the store itself cannot keep).
      chmod -R u+w app
      (cd ${docmost} && ${pkgs.findutils}/bin/find . -name node_modules -prune -print) | while read -r d; do
        ln -s ${docmost}/"$d" app/"$d"
      done
    '';
  };

  # The image Neo runs. nix2container, not dockerTools: a load of a stream
  # produced and read the whole tar every time (96 s and 132 s measured on
  # meilen, once per copy), nix2container copies only the blobs Docker lacks,
  # and Neo refuses dockerTools images. `nix2container` is Neo's pin, given to a
  # NixOS module as the module argument of that name and to perSystem as the
  # argument of that name; this plugin has no nix2container input of its own.
  #
  # `name` is the image repository: each copy of the plugin loads its own.
  mkImage = {
    name,
    nix2container,
  }:
    nix2container.buildImage {
      inherit name;
      copyToRoot = [imageRoot];
      # The owner and the modes the Nix store cannot keep: Docmost runs as
      # 1000:1000 and writes into /app and $HOME. dockerTools did this with
      # chown / chmod under fakeroot.
      perms = [
        {
          path = imageRoot;
          regex = "/(app|home/node)($|/)";
          # u+w over a tree of 0444 and 0555 files, without flattening +x.
          orMode = "0200";
          uid = 1000;
          gid = 1000;
          uname = "node";
          gname = "node";
        }
        {
          path = imageRoot;
          regex = "/tmp$";
          mode = "1777";
        }
      ];
      # One layer per big store path (node, the node_modules closure), so a
      # Docmost release copies /app and not the whole image.
      maxLayers = 40;
      config = {
        User = "1000:1000";
        WorkingDir = "/app/apps/server";
        Cmd = ["${nodejs}/bin/node" "dist/main"];
        Env = [
          "NODE_ENV=production"
          "HOME=/home/node"
          "SSL_CERT_FILE=/etc/ssl/certs/ca-bundle.crt"
        ];
        ExposedPorts."3000/tcp" = {};
        Volumes."/app/data/storage" = {};
        Labels."org.opencontainers.image.source" = "https://github.com/syntelis/docmost.neo";
        Labels."org.opencontainers.image.version" = version;
      };
    };
in {
  inherit source docmost mkImage version;
}
