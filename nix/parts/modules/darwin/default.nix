# NOTE: docs for nix-darwin found
# https://daiderd.com/nix-darwin/manual/index.html
# macOS user-specific defaults using home-manager's built-in support
#
# VALIDATION BEST PRACTICES:
# 1. Test settings manually first: `defaults write com.apple.finder ShowStatusBar -bool true`
# 2. Check existing settings: `defaults read com.apple.finder`
# 3. Use `defaults domains` to see available domains
# 4. Invalid domains/keys will build but silently fail to apply
# 5. Some settings require logout/restart to take effect
# 6. Case sensitivity matters for both domains and keys
# 7. Not all `defaults` commands have targets.darwin.defaults equivalents
let
  module =
    {
      config,
      pkgs,
      inputs,
      ...
    }:
    let
      screenshotsDir = "/Users/${config.my.username}/Desktop/screenshots";
    in
    {
      imports = [
        inputs.self.modules.darwin.hammerspoon
        inputs.self.modules.darwin.karabiner
        inputs.self.modules.darwin.sketchybar
        inputs.self.modules.darwin.userscripts
      ];

      system.primaryUser = config.my.username;

      # enable sudo authentication with Touch ID
      security.pam.services.sudo_local.touchIdAuth = true;

      nix-homebrew = {
        enable = true;
        enableRosetta = pkgs.stdenv.hostPlatform.isAarch64;
        user = config.my.username;
        trust.taps = map (tap: tap.name) config.homebrew.taps;
      };

      environment.variables = {
        # /usr/bin/git is an xcrun shim and follows xcode-select, which points at Nix's SDK.
        # `xcrun -f git` -> `/run/current-system/sw/bin/git`
        HOMEBREW_GIT_PATH = "/Library/Developer/CommandLineTools/usr/bin/git";
      };

      homebrew = {
        enable = true;
        global = {
          brewfile = true;
        };
        onActivation = {
          autoUpdate = true;
          upgrade = true;
          cleanup = "zap";
          # Run zap cleanup without the interactive [y/n] confirmation prompt.
          extraFlags = [ "--force-cleanup" ];
          extraEnv = {
            HOMEBREW_GIT_PATH = "/Library/Developer/CommandLineTools/usr/bin/git";
            SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
            GIT_SSL_CAINFO = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
            HOMEBREW_NO_ANALYTICS = "1";
          };
        };
      };

      system = {
        startup.chime = false;
        defaults = {
          # ".GlobalPreferences".com.apple.sound.beep.sound = "Funk";
          LaunchServices.LSQuarantine = false;
          SoftwareUpdate.AutomaticallyInstallMacOSUpdates = true;
          loginwindow.GuestEnabled = false;
          NSGlobalDomain = {
            AppleFontSmoothing = 2;
            AppleKeyboardUIMode = 3;
            AppleMeasurementUnits = "Centimeters";
            AppleMetricUnits = 1;
            ApplePressAndHoldEnabled = false;
            AppleShowAllExtensions = true;
            AppleShowScrollBars = "Automatic";
            AppleTemperatureUnit = "Celsius";
            InitialKeyRepeat = 10;
            KeyRepeat = 1;
            NSAutomaticCapitalizationEnabled = false;
            NSAutomaticDashSubstitutionEnabled = false;
            NSAutomaticQuoteSubstitutionEnabled = false;
            NSAutomaticSpellingCorrectionEnabled = false;
            NSDocumentSaveNewDocumentsToCloud = false;
            # Hide the icons macOS 26 added next to menu items
            NSMenuEnableActionImages = false;
            NSNavPanelExpandedStateForSaveMode = true;
            NSNavPanelExpandedStateForSaveMode2 = true;
            NSTableViewDefaultSizeMode = 2;
            NSTextShowsControlCharacters = true;
            NSWindowResizeTime = 0.001;
            PMPrintingExpandedStateForPrint = true;
            PMPrintingExpandedStateForPrint2 = true;
            _HIHideMenuBar = true;
            "com.apple.mouse.tapBehavior" = 1;
            "com.apple.sound.beep.feedback" = 0;
            "com.apple.springing.delay" = 0.0;
            "com.apple.springing.enabled" = true;
          };

          dock = {
            # I like an empty dock, I don't use it.
            persistent-apps = [ ];
            orientation = "bottom";
            autohide = true;
            autohide-delay = 0.0;
            autohide-time-modifier = 0.0;
            dashboard-in-overlay = true;
            expose-animation-duration = 0.1;
            expose-group-apps = false;
            launchanim = false;
            mineffect = "genie";
            minimize-to-application = true;
            mouse-over-hilite-stack = true;
            show-process-indicators = false;
            show-recents = false;
            showhidden = true;
            static-only = true;
            tilesize = 32;
            # Hot corners, disable all of them.
            wvous-tl-corner = 1;
            # wvous-tl-modifier = 0;
            wvous-tr-corner = 1;
            # wvous-tr-modifier = 0;
            wvous-bl-corner = 1;
            # wvous-bl-modifier = 0;
            wvous-br-corner = 1;
            # wvous-br-modifier = 0;
          };

          menuExtraClock = {
            Show24Hour = true;
            ShowDate = 1; # always
            ShowDayOfWeek = true;
          };

          finder = {
            AppleShowAllExtensions = true;
            # QuitMenuItem = true;
            _FXShowPosixPathInTitle = false; # Keep the Finder title uncluttered.
            FXPreferredViewStyle = "Nlsv"; # List view
            ShowStatusBar = true;
          };

          trackpad = {
            Clicking = true;
            TrackpadRightClick = true;
          };

          screencapture = {
            disable-shadow = true;
            type = "png";
            show-thumbnail = false;
            location = screenshotsDir;
          };

          universalaccess = {
            reduceMotion = true;
            reduceTransparency = true;
          };

          # Extra config not directly supported by nix-darwin
          CustomUserPreferences = {
            NSGlobalDomain = {
              # Add a context menu item for showing the Web Inspector in web views
              WebKitDeveloperExtras = true;
              AppleInterfaceStyle = "Dark";
            };
            "com.apple.finder" = {
              NewWindowTargetPath = "file:///Users/${config.my.username}/";
              WarnOnEmptyTrash = false;
              ShowExternalHardDrivesOnDesktop = true;
              ShowHardDrivesOnDesktop = true;
              ShowMountedServersOnDesktop = true;
              ShowRemovableMediaOnDesktop = true;
              _FXSortFoldersFirst = true;
              FXEnableExtensionChangeWarning = false;
            };
            "com.apple.dock" = {
              # make the MacOS app switcher appear on all displays
              # https://til.codeinthehole.com/posts/how-to-make-the-macos-app-switcher-appear-on-all-displays/
              appswitcher-all-displays = true;
              launchanim = false;
            };
            "com.apple.desktopservices" = {
              # Avoid creating .DS_Store files on network or USB volumes
              DSDontWriteNetworkStores = true;
              DSDontWriteUSBStores = true;
            };
            "com.apple.screencapture" = {
              # HDR screenshots use HEIC regardless of the configured screenshot type
              captureHDR = false;
            };
            "com.apple.screensaver" = {
              # Require password immediately after sleep or screen saver begins
              askForPassword = 1;
              askForPasswordDelay = 0;
            };
            "com.apple.Safari" = {
              # Privacy: don’t send search queries to Apple
              UniversalSearchEnabled = false;
              SuppressSearchSuggestions = true;
              # Press Tab to highlight each item on a web page
              WebKitTabToLinksPreferenceKey = true;
              ShowFullURLInSmartSearchField = true;
              # Prevent Safari from opening ‘safe’ files automatically after downloading
              AutoOpenSafeDownloads = false;
              ShowFavoritesBar = false;
              IncludeInternalDebugMenu = true;
              IncludeDevelopMenu = true;
              WebKitDeveloperExtrasEnabledPreferenceKey = true;
              WebContinuousSpellCheckingEnabled = true;
              WebAutomaticSpellingCorrectionEnabled = false;
              AutoFillFromAddressBook = false;
              AutoFillCreditCardData = false;
              AutoFillMiscellaneousForms = false;
              WarnAboutFraudulentWebsites = true;
              WebKitJavaEnabled = false;
              WebKitJavaScriptCanOpenWindowsAutomatically = false;
              "com.apple.Safari.ContentPageGroupIdentifier.WebKit2TabsToLinks" = true;
              "com.apple.Safari.ContentPageGroupIdentifier.WebKit2DeveloperExtrasEnabled" = true;
              "com.apple.Safari.ContentPageGroupIdentifier.WebKit2BackspaceKeyNavigationEnabled" = false;
              "com.apple.Safari.ContentPageGroupIdentifier.WebKit2JavaEnabled" = false;
              "com.apple.Safari.ContentPageGroupIdentifier.WebKit2JavaEnabledForLocalFiles" = false;
              "com.apple.Safari.ContentPageGroupIdentifier.WebKit2JavaScriptCanOpenWindowsAutomatically" = false;
            };
            "com.apple.AdLib" = {
              allowApplePersonalizedAdvertising = false;
            };
            "com.apple.print.PrintingPrefs" = {
              # Automatically quit printer app once the print jobs complete
              "Quit When Finished" = true;
            };
            "com.apple.SoftwareUpdate" = {
              AutomaticCheckEnabled = true;
              # Download newly available updates in background
              AutomaticDownload = 1;
              # Install System data files & security updates
              CriticalUpdateInstall = 1;
            };
            "com.apple.TimeMachine".DoNotOfferNewDisksForBackup = true;
            # Prevent Photos from opening automatically when devices are plugged in
            "com.apple.ImageCapture".disableHotPlug = true;
            # Turn on app auto-update
            "com.apple.commerce".AutoUpdate = true;

            "com.raycast.macos" = {
              # cmd-space
              raycastGlobalHotkey = "Command-49";
              raycastShouldFollowSystemAppearance = true;
              showGettingStartedLink = false;
              onboardingCompleted = true;
              "emojiPicker_skinTone" = "mediumLight";
              "permissions.folders.read:/Users/${config.my.username}/Desktop" = true;
              "permissions.folders.read:/Users/${config.my.username}/Documents" = true;
              "permissions.folders.read:/Users/${config.my.username}/Downloads" = true;
              "permissions.folders.read:cloudStorage" = true;
              useHyperKeyIcon = 1;
            };
          };
        };

        keyboard = {
          enableKeyMapping = true;
          remapCapsLockToEscape = true;
        };
      };

      # macOS silently falls back to saving screenshots on the Desktop when the
      # configured location does not exist, and a root-run activation script
      # would leave a directory screencapture cannot write to, so create it as
      # the user via Home Manager.
      home-manager.users."${config.my.username}" =
        { lib, ... }:
        {
          home.activation.screencapture = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
            echo ":: -> Running screencapture home-manager activation..."
            mkdir -p ${screenshotsDir}
          '';
        };
    };
in
{
  flake.modules.darwin.defaults = module;
}
