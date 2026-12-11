{
  systems = [
    "aarch64-darwin"
    "x86_64-linux"
  ];

  imports = [
    ./lib.nix
    ../modules/base/default.nix
    ../modules/darwin/default.nix
    ../modules/darwin/hammerspoon.nix
    ../modules/darwin/karabiner.nix
    ../modules/darwin/userscripts.nix
    ../modules/shared/user-shell.nix
    ../modules/shared/mail.nix
    ../modules/shared/gui.nix
    ../modules/shared/ssh.nix
    ../modules/shared/git.nix
    ../modules/shared/bat.nix
    ../modules/shared/ripgrep.nix
    ../modules/shared/yazi.nix
    ../modules/shared/tmux.nix
    ../modules/shared/rex.nix
    ../modules/shared/vim.nix
    ../modules/shared/ai.nix
    ../modules/shared/zk.nix
    ../modules/shared/gpg.nix
    ../modules/shared/kitty.nix
    ../modules/shared/mpv.nix
    ../modules/shared/discord.nix
    ../modules/shared/misc.nix
    ../modules/shared/python.nix
    ../modules/shared/jujutsu.nix
    ../modules/shared/yt-dlp.nix
    ../modules/shared/node.nix
    ../modules/shared/go.nix
    ../modules/shared/rust.nix
    ../modules/shared/agenix.nix
    ../modules/shared/bun.nix
    ../hosts/rocket/default.nix
    ../hosts/alcantara/default.nix
    ../hosts/nixos/default.nix
    ../outputs/overlays.nix
    ../outputs/pkgs.nix
    ../outputs/checks.nix
    ../outputs/formatter.nix
    ../outputs/devshells.nix
    ../outputs/apps.nix
    ../outputs/templates.nix
  ];

  flake.modules =
    let
      mkSystemBase =
        {
          runtimeImports,
          autoOptimiseStore,
          optimiseAutomatic,
          trustedUsers,
          extraFonts,
          homePrefix,
          systemStateVersion,
          homeStateVersion,
        }:
        {
          config,
          pkgs,
          lib,
          inputs,
          ...
        }:
        {
          imports = [
            inputs.self.modules.generic.base
            {
              options.my.fonts.pragmatapro.enable = lib.mkOption {
                type = lib.types.bool;
                default = true;
                description = "Install Pragmata Pro from the locally supplied archive.";
              };
            }
          ]
          ++ runtimeImports inputs;

          system.configurationRevision = inputs.self.rev or inputs.self.dirtyRev or null;

          nix = {
            enable = true;
            channel.enable = false;
            nixPath =
              if pkgs.stdenv.hostPlatform.isDarwin then
                {
                  inherit (inputs) nixpkgs;
                  inherit (inputs) darwin;
                  inherit (inputs) home-manager;
                }
              else
                [
                  "nixpkgs=${inputs.nixpkgs}"
                  "darwin=${inputs.darwin}"
                  "home-manager=${inputs.home-manager}"
                ];
            package = pkgs.nix;
            settings = {
              trusted-users = trustedUsers;
              experimental-features = [
                "nix-command"
                "flakes"
              ];
              auto-optimise-store = autoOptimiseStore;
              substituters = [
                "https://cache.nixos.org"
                "https://nix-community.cachix.org"
                "https://nixpkgs.cachix.org"
                "https://yazi.cachix.org"
                "https://cache.numtide.com"
              ];
              trusted-public-keys = [
                "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
                "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
                "nixpkgs.cachix.org-1:q91R6hxbwFvDqTSDKwDAV4T5PxqXGxswD8vhONFMeOE="
                "yazi.cachix.org-1:Dcdz63NZKfvUCbDGngQDAZq6kOroIrFoyO064uvLh8k="
                "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
              ];
              keep-derivations = true;
              keep-outputs = true;
            };
            optimise.automatic = optimiseAutomatic;
          };

          # Replaces nix.gc: `--delete-older-than` keeps only the current
          # generation once the others are older than 3 days, while `--keep`
          # always leaves rollback targets.
          programs.nh = {
            enable = true;
            clean = {
              enable = true;
              # nix-collect-garbage never removed nix-direnv gcroots; without
              # --no-direnv, nh would drop the ones older than --keep-since.
              extraArgs = "--keep 3 --keep-since 3d --no-direnv";
            };
          };

          fonts.packages =
            lib.optional config.my.fonts.pragmatapro.enable pkgs.pragmatapro ++ extraFonts pkgs;

          nixpkgs = {
            config.allowUnfree = true;
            overlays = inputs.self.lib.commonOverlays;
          };

          time.timeZone = config.my.timezone;

          documentation = {
            enable = true;
            info.enable = true;
            man.enable = true;
          };

          my.user.home = "${homePrefix}/${config.my.username}";

          system.stateVersion = systemStateVersion;
          home-manager.users."${config.my.username}".home.stateVersion = homeStateVersion config;
        };
    in
    {
      darwin.system-base = mkSystemBase {
        runtimeImports = inputs: [
          inputs.home-manager.darwinModules.home-manager
          inputs.nix-homebrew.darwinModules.nix-homebrew
          inputs.agenix.darwinModules.default
        ];
        autoOptimiseStore = false;
        optimiseAutomatic = true;
        trustedUsers = [ "@admin" ];
        extraFonts = _: [ ];
        homePrefix = "/Users";
        systemStateVersion = 5;
        homeStateVersion = _: "24.05";
      };

      nixos.system-base = mkSystemBase {
        runtimeImports = inputs: [
          inputs.home-manager.nixosModules.home-manager
          inputs.agenix.nixosModules.default
        ];
        autoOptimiseStore = true;
        optimiseAutomatic = false;
        trustedUsers = [ "@wheel" ];
        homePrefix = "/home";
        extraFonts =
          pkgs: with pkgs; [
            noto-fonts
            noto-fonts-cjk-sans
            noto-fonts-color-emoji
            fira-code
            fira-code-symbols
            mplus-outline-fonts.githubRelease
            dina-font
            proggyfonts
            nerd-fonts.fira-code
            nerd-fonts.droid-sans-mono
          ];
        systemStateVersion = "24.05";
        homeStateVersion = config: config.system.stateVersion;
      };
    };
}
