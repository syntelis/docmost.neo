# Hermes skill for <prefix>-docmost (see default.nix), from Neo's built-in
# Docmost skill (MIT, see NOTICE) with the names of this copy.
{...}: {
  neoPlugin.modules.docmost-stack-skills = {
    config,
    lib,
    plugin,
    ...
  }: let
    name = plugin.name "docmost";
    image = "${plugin.name "docmost-agpl"}-image";
  in
    lib.optionalAttrs (plugin.prefix != "") {
      config.neo.services.${name}.skill.conf = lib.neo.mkServiceSkill {
        service = name;
        inherit config;
        description = "Docmost wiki${plugin.label} (AGPL build), pages, workspaces";
        tags = ["neo" "docmost" "wiki" "docs"];
        title = "Neo · Docmost${plugin.label}";
        body = ''
          ## When to Use
          Collaborative wiki pages, workspaces, real-time editing, knowledge base health.

          ## Architecture notes
          - This is a second Docmost, separate from Neo's own `docmost` service: its own containers, database, appdata (`${config.neo.core.volumes.appdata}/${name}`), subdomain and settings (`services.${name}`)
          - The app image is built with Nix from Docmost's AGPL source (enterprise code removed, plugin patches applied) and loaded by `${image}` before `docker-${name}`; Neo's image updater cannot pull it and leaves it alone. A new Docmost version comes with a new commit of the plugin
          - Containers: `${name}` (app), `${name}-db` (Postgres 18), `${name}-redis` (Redis 8 AOF)
          - Public URL must match `APP_URL` (Neo sets `https://<subdomain>.<domain>`)
          - `/api/health` is on publicPaths (tinyauth bypass) for probes
          - Real-time editor needs WebSockets (SWAG `proxy.conf` already enables Upgrade/Connection)
          - `sso` (default on, needs tinyauth): `${name}-sso` bridge signs tinyauth users in on `/login`; accounts are created on first visit and join "Everyone" (writer in the default space)
          - Admin role from `admins` (usernames/emails) / `adminGroups` (OAuth groups), synced at each sign-in; both empty → first user becomes admin, roles left to the UI
          - `${name}-sso-setup` creates the workspace (service account `docmost-sso@neo.invalid` as owner) or adds that account as admin, and sets all passwords to HMAC(appSecret-derived key, email)
          - `${name}-space-admins` (timer, each minute, with `sso`): workspace admins become admins of every non-personal space, in SQL with `added_by_id` = service account; only those grants are revoked when someone stops being a workspace admin. Removing someone from `admins` changes their workspace role at their next sign-in, so the grants go then
          - `syncGroups`: OAuth group names (exact match on `Remote-Groups`) that `${name}-sso-setup` creates as Docmost groups; at each sign-in the bridge adds the user to those they are in and logs `<email>: groups to copy: …` with the sign-in groups it got. With `sso`, Docmost sessions last 5 days (`JWT_TOKEN_EXPIRES_IN`), so existing users pass the bridge again within that time. Additive only, membership in Docmost is never removed by Neo, and spaces are shared with these groups by hand
          - Neo's SQL (`${name}-space-admins`, `${name}-sso-setup`) fails loudly: the error goes to the unit's journal, a marker in `/run/neo/${name}/` makes `${name}-sso` and `${name}-mcp` refuse every sign-in, and the next good run removes it. Open sessions (up to 5 days with `sso`) and issued MCP tokens keep working
          - SWAG returns 403 for Docmost password/setup/invite-accept APIs and redirects their pages to `/login`; Docmost logout goes to tinyauth `/logout`
          - `mcp` (default on, needs `sso`): `${name}-mcp` serves MCP at `https://<subdomain>.<domain>/mcp` (tools: list_spaces, search_pages, list_pages, get_page, create_page, edit_page, update_page, move_page, delete_page, upload_file; Markdown in/out, with fixes for Docmost's table-header and math conversion bugs so get_page output can be written back unchanged; whole-page rewrites refuse pages with content Markdown cannot carry unless dropUnsupported; upload_file sends a url / base64 / text file through Docmost's /api/files/upload and appends it as an image, video, audio or attachment node, url fetches limited to public addresses) and is its own OAuth server (dynamic registration + PKCE). Only `/mcp/oauth/authorize` is behind tinyauth; the user approves the client there, then tools run as that Docmost user. Tokens are signed with an appSecret-derived key (1 h access, refresh up to 30 days)

          ## Credentials
          - Neo: `services.${name}.appSecret` (32+ chars), `dbPassword` (internal DB only)
          - App users: with `sso`, from tinyauth (no Docmost password); without, create on first visit / invites
          - Edge: tinyauth

          ## Procedures
          1. Health-check containers (derived cheatsheet)
          2. Open UI via tinyauth, complete workspace setup if first boot
          3. Probe `https://${name}.<domain>/api/health` (publicPaths) for 200

          ## Pitfalls
          - Leaving `appSecret` as the Docker default prevents startup
          - `dbPassword` is not the web UI password
          - Wrong domain / APP_URL breaks links and the editor
          - Do not clear appdata without confirmation — destroys wiki and DB
          - Postgres 18 volume is `/var/lib/postgresql` (not `.../data`)
          - With `sso`, a Docmost account whose email differs from the tinyauth email is not matched: a new account is created
          - "Sign-in is blocked" means Neo's SQL no longer fits Docmost's schema, usually after an image update: read `just logs ${name}-space-admins` and `just logs ${name}-sso-setup`, and fix the SQL in the plugin's `modules/services/docmost/default.nix`. Emergency access: `systemctl stop ${name}-space-admins.timer ${name}-sso-setup` and delete the files in `/run/neo/${name}/`
          - Changing `appSecret` re-keys all SSO passwords (setup unit reruns); sessions are invalidated

          ## Verification
          - Units active; `/api/health` returns 200; UI loads after tinyauth (302 to login when unauthenticated)
          - SSO: `just logs ${name}-sso-setup` ends in "done"; `docker logs ${name}-sso` shows `created <email>` on first sign-in
          - Space admins: `just logs ${name}-space-admins` has no errors; a workspace admin's `list_spaces` role is `admin`
          - MCP: `curl https://${name}.<domain>/.well-known/oauth-protected-resource/mcp` → 200 JSON; unauthenticated `POST /mcp` → 401 with `WWW-Authenticate: Bearer resource_metadata=…`; `docker logs ${name}-mcp` shows `authorized '<client>' for <email>`
          - Connect a client: `claude mcp add --transport http ${name} https://${name}.<domain>/mcp`, then `/mcp` → authenticate
        '';
      };
    };
}
