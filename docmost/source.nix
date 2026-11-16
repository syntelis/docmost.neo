# Docmost's source as this plugin builds it, from the upstream release in the
# `docmost` flake input:
#
# 1. Everything under the Docmost Enterprise License is removed: the web app's
#    src/ee, packages/ee, packages/base-formula and the server's ee submodule
#    (never in the GitHub tarball, removed in case it ever is).
# 2. The AGPL stand-ins in ./agpl take their place, so the AGPL code that
#    imports them still builds (and upstream's lockfile and Dockerfile stay as
#    they are).
# 3. A guard fails the build if any file still carries the Enterprise License.
# 4. ./patches are applied in order, without fuzz, so a patch whose context
#    changed upstream fails here instead of landing in the wrong place.
# 5. The version becomes <upstream>+syntelis.<./syntelis-version> in the root,
#    server and client package.json, so Docmost's settings show which build
#    runs. Semver ignores the "+..." part, so the update hint still compares
#    against upstream releases.
#
# Building this derivation is the quick test that the patches still apply:
#   nix build .#source
{
  pkgs,
  src,
}: let
  upstreamVersion = (builtins.fromJSON (builtins.readFile "${src}/package.json")).version;
  syntelisVersion = pkgs.lib.trim (builtins.readFile ./syntelis-version);
  version = "${upstreamVersion}+syntelis.${syntelisVersion}";
in
  pkgs.runCommand "docmost-agpl-source-${version}" {
    nativeBuildInputs = [pkgs.patch pkgs.jq];
    passthru = {inherit version upstreamVersion syntelisVersion;};
  } ''
    cp -r ${src} $out
    chmod -R u+w $out
    cd $out

    rm -rf apps/client/src/ee packages/ee packages/base-formula apps/server/src/ee
    cp -r ${./agpl/client-ee} apps/client/src/ee
    cp -r ${./agpl/base-formula} packages/base-formula
    chmod -R u+w apps/client/src/ee packages/base-formula

    if leftovers=$(grep -rlI "Docmost Enterprise License" .); then
      echo "Files under the Docmost Enterprise License remain in Docmost ${version}:" >&2
      echo "$leftovers" >&2
      echo "Remove them in docmost/source.nix (and add AGPL stand-ins if AGPL code imports them)." >&2
      exit 1
    fi

    for p in ${./patches}/*.patch; do
      echo "applying $(basename "$p")"
      if ! patch -p1 --forward --batch --fuzz=0 --no-backup-if-mismatch < "$p"; then
        echo "$(basename "$p") does not apply to Docmost ${version}; see 'Updating Docmost' in README.md" >&2
        exit 1
      fi
    done
    find . -name '*.orig' -delete

    for f in package.json apps/server/package.json apps/client/package.json; do
      jq --arg v ${pkgs.lib.escapeShellArg version} '.version = $v' "$f" > "$f.new"
      mv "$f.new" "$f"
    done
  ''
