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

  # The image has upstream's layout: Docmost in /app, run from /app/apps/server
  # (it resolves its storage as <cwd>/../../data/storage, the volume). /app is a
  # real copy, without node_modules, because Docmost writes into it at startup
  # (apps/client/dist/index.html gets the runtime config). The node_modules
  # directories (the bulk) are symlinks into the store.
  # `name` is the image repository: each copy of the plugin loads its own.
  mkImage = name:
    pkgs.dockerTools.streamLayeredImage {
      inherit name;
      contents = [
        pkgs.dockerTools.caCertificates
        (pkgs.dockerTools.fakeNss.override {
          extraPasswdLines = ["node:x:1000:1000::/home/node:/bin/false"];
          extraGroupLines = ["node:x:1000:"];
        })
      ];
      fakeRootCommands = ''
        mkdir -p app/data/storage home/node tmp
        chmod 1777 tmp
        ${pkgs.gnutar}/bin/tar -C ${docmost} --exclude=node_modules -cf - . | ${pkgs.gnutar}/bin/tar -C app -xf -
        (cd ${docmost} && ${pkgs.findutils}/bin/find . -name node_modules -prune -print) | while read -r d; do
          ln -s ${docmost}/"$d" app/"$d"
        done
        chmod -R u+w app
        chown -R 1000:1000 app home/node
      '';
      enableFakechroot = false;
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
