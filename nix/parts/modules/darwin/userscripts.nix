let
  module =
    {
      config,
      pkgs,
      lib,
      ...
    }:
    let
      inherit (config.my) dotfilesDir;
      homeDir = "/Users/${config.my.username}";
    in
    {
      config = {
        # Serves config/userscripts from the checkout, not the store, so a
        # saved edit is live at once and Violentmonkey/Stylus pick it up on
        # their next update check. See config/userscripts/README.md.
        launchd.user.agents."userscripts" = {
          command = lib.concatStringsSep " " [
            (lib.getExe pkgs.static-web-server)
            "--host 127.0.0.1"
            "--port 7337"
            "--root ${dotfilesDir}/config/userscripts"
            # index.html builds the list from these JSON listings.
            "--directory-listing true"
            "--directory-listing-format json"
            # Extensions must see an edit on their next check, not a cached
            # copy.
            "--cache-control-headers false"
            "--compression false"
            "--ignore-hidden-files true"
            "--log-level warn"
          ];

          serviceConfig = {
            ProcessType = "Background";
            RunAtLoad = true;
            KeepAlive = true;
            StandardOutPath = "${homeDir}/Library/Logs/userscripts-output.log";
            StandardErrorPath = "${homeDir}/Library/Logs/userscripts-error.log";
          };
        };
      };
    };
in
{
  flake.modules.darwin.userscripts = module;
}
