let
  module =
    let
      commonModule =
        # This is handcrafted setup to keep the same performance characteristics I had
        # before using nix or even improve it. Simple rules followed here are:
        #
        # - Setup things as early as possible when the shell runs
        # - Inline files when possible instead of souring then
        # - User specific shell files are to override or for machine specific setup
        {
          pkgs,
          lib,
          config,
          inputs,
          ...
        }:
        let
          inherit (config.my.user) home;
          inherit (config.my)
            devFolder
            hostConfigHome
            company
            dotfilesDir
            ;
          inherit (config.home-manager.users."${config.my.username}") xdg;

          local_zshrc = "${hostConfigHome}/zshrc";
          zdotdir = "${xdg.configHome}/zsh";

          mkExportedShellVars =
            vars:
            lib.concatLines (lib.mapAttrsToList (name: value: "export ${lib.toShellVar name value}") vars);

          # Cache only init code that is independent of the runtime environment.
          # Regenerate it whenever the package hash changes to avoid running
          # these generators on every interactive shell startup.
          # Keep any generator state inside the sandbox.
          mkShellInit =
            name: cmd:
            pkgs.runCommand "${name}-init.zsh" { } ''
              export HOME="$TMPDIR"
              ${cmd} > $out
            '';

          fzfPreviewCommand = "COLORTERM=truecolor previewer {}";
          fzfCtrlTCommand = "${lib.getExe pkgs.fd} --strip-cwd-prefix --hidden --follow --no-ignore-vcs";

          # Single source for listing colors: "eza:"-prefixed lines become
          # EZA_COLORS (eza-only UI keys), the rest become LS_COLORS.
          listingColorLines = lib.filter (l: l != "" && !lib.hasPrefix "#" l) (
            lib.splitString "\n" (builtins.readFile ../../../../config/zsh.d/ls_colors)
          );

          zshInteractiveLocalVars = {
            CDPATH = ".:${home}:${home}/${devFolder}";
            KEYTIMEOUT = "1";
            SPROMPT = "zsh: correct %F{red}'%R'%f to %F{blue}'%r'%f [%B%Uy%u%bes, %B%Un%u%bo, %B%Ue%u%bdit, %B%Ua%u%bbort]?";
          };

          zshInteractiveExportedVars = {
            # ANSI colors follow the terminal's dark/light palette automatically.
            EZA_COLORS = lib.concatStringsSep ":" (
              map (lib.removePrefix "eza:") (lib.filter (lib.hasPrefix "eza:") listingColorLines)
            );
            LS_COLORS = lib.concatStringsSep ":" (lib.filter (l: !lib.hasPrefix "eza:" l) listingColorLines);
            EZA_ICON_SPACING = "2";
            FZF_PREVIEW_COMMAND = fzfPreviewCommand;
            FZF_CTRL_T_COMMAND = fzfCtrlTCommand;
            FZF_ALT_C_COMMAND = "${fzfCtrlTCommand} --type d .";
            FZF_DEFAULT_COMMAND = "${fzfCtrlTCommand} --type f";
            FZF_ALT_C_OPTS = "--preview='(${fzfPreviewCommand}) 2> /dev/null'";
            FZF_CTRL_R_OPTS = "--preview 'echo {}' --preview-window down:3:wrap:hidden --bind 'ctrl-y:execute-silent(echo -n {2..} | pbcopy)+abort' --header 'Press CTRL-Y to copy command into clipboard'";
            FZF_CTRL_T_OPTS = "--preview-window right:border-left:60%:hidden --preview='(${fzfPreviewCommand})'";
            FZF_DEFAULT_OPTS = "--border thinblock --prompt='» ' --pointer='▶' --marker='✓ ' --reverse --tabstop 2 --color=bg+:-1,marker:010 --gutter ' ' --separator='' --bind '?:toggle-preview' --info inline-right";
          };
        in
        {
          config = lib.mkMerge [
            {
              environment = {
                shells = [
                  pkgs.bashInteractive
                  pkgs.zsh
                ];
                shellAliases = {
                  cp = "cp -iv";
                  ln = "ln -iv";
                  mv = "mv -iv";
                  rm = "rm -i";
                  mkdir = "mkdir -p";
                  sudo = "sudo ";
                  type = "type -a";
                  c = "clear";
                  df = "df -kh";
                  du = "du -kh";
                  fd = "fd --hidden";
                  history-stat = "fc -l 1 | awk '{print $2}' | sort | uniq -c | sort -n -r | head";
                  history = "fc -il 1";
                  jobs = "jobs -l";
                  play = "mx ϟ";
                  top = "btop";
                  l = "eza --all --long --color-scale=all --group-directories-first --sort=type --hyperlink --icons=auto --octal-permissions";
                  ll = "eza --icons --tree --group-directories-first --all --level=2";
                  lt = "eza --tree --group-directories-first --all";
                  grep = "grep --color=auto";
                  get = "wget --continue --progress=bar --timestamping";
                };

                variables =
                  # ====================================================
                  # This list gets set in alphabetical order.
                  # So care needs to be taken if two env vars depend on each other
                  #
                  # Allowed variables is only $HOME
                  # Everything else has to be explicit
                  # ====================================================
                  rec {
                    ADBLOCK = "true";
                    AWS_CONFIG_FILE = "${xdg.configHome}/aws/config";
                    AWS_SHARED_CREDENTIALS_FILE = "${xdg.configHome}/aws/credentials";
                    COLORTERM = "truecolor";
                    COMPANY = company;
                    DOCKER_CONFIG = "${xdg.configHome}/docker";
                    DOTFILES = dotfilesDir;
                    DO_NOT_TRACK = "1"; # Future proof? https://consoledonottrack.com/
                    GATSBY_TELEMETRY_DISABLED = "1";
                    # See: https://cli.github.com/telemetry
                    GH_TELEMETRY = "false";
                    GITHUB_USER = config.my.github_username;
                    # https://github.blog/2022-04-12-git-security-vulnerability-announced/
                    GIT_CEILING_DIRECTORIES = dirOf home;
                    HOMEBREW_INSTALL_BADGE = "⚽️";
                    HOMEBREW_NO_ANALYTICS = "1";
                    HOST_CONFIGS = "${hostConfigHome}";
                    # Set the default Less options.
                    # Avoid -X: it skips terminal initialization, which disables
                    # mouse/scroll input and can leave less unresponsive to keys
                    # (e.g. q) under tmux. --redraw-on-quit keeps the final screen
                    # visible after quitting without disabling terminal setup.
                    LESS = "-F -g -i -M -R -S -w --redraw-on-quit --mouse --wheel-lines=3";
                    # LESSOPEN = "|${lib.getExe pkgs.lesspipe}.sh %s";
                    NEXT_TELEMETRY_DISABLED = "1";
                    NOTES_DIR = "${PERSONAL_STORAGE}/notes/main";
                    PAGER = "less";
                    PERSONAL_STORAGE = "$HOME/Sync";
                    PROJECTS = "$HOME/${devFolder}";
                    ZCOMPDUMP_PATH = "${zdotdir}/.zcompdump";
                    # Keep a ZDOTDIR that is already set: Rex resumes a program by
                    # pointing ZDOTDIR at its own .zshenv, which then restores ours
                    # (or unsets it, so ~/.zshenv sets it again).
                    ZDOTDIR = "\${ZDOTDIR:-${zdotdir}}";
                    # I use a single zk notes dir, so set it and forget
                    ZK_NOTEBOOK_DIR = "${NOTES_DIR}";
                    _ZO_DATA_DIR = "${xdg.configHome}/zoxide";
                  };

                systemPackages = with pkgs; [
                  cachix
                  curl
                  direnv
                  fzf
                  grc
                  btop
                  jq
                  pass
                  nix-direnv
                  nh
                  pandoc
                  ripgrep
                  rsync
                  wget
                  zoxide
                  mise
                  devenv
                  (pkgs.writeShellScriptBin "nixup" ''
                    pushd "$DOTFILES"/ || exit
                    nix flake update
                    # Provided by the ai module; absent on hosts without it.
                    if command -v update-pi-extension-types >/dev/null; then
                      update-pi-extension-types
                    fi
                    popd
                  '')
                ];
              };

              my = {
                user = {
                  shell = pkgs.zsh;
                  packages = with pkgs; [
                    _1password-cli
                    # Called by the Claude/Codex hooks, the pi extension, and the
                    # Ctrl-R widget; see nix/pkgs/zh/README.md.
                    zh
                    # buku
                    eza
                    fd
                    ffmpeg
                    glow
                    hcron
                    shellcheck
                    shfmt # Doesn't work with zsh, only sh & bash
                    (imagemagick.override {
                      ghostscriptSupport = true;
                    })
                    ghostscript # to preview PDFs as images
                    poppler-utils # to preview PDFs as text
                    circumflex # HN CLI reader
                  ];
                };
              };

              system.activationScripts.postActivation.text = ''
                echo ":: -> Running shell activationScript..."
                if [ ! -e "${local_zshrc}" ]; then
                	mkdir -p "$(dirname "${local_zshrc}")"

                  # Quoted delimiter: the $(...) lookups must land in the file
                  # literally and run at shell startup, not expand while the
                  # activation script writes it; <<- strips the leading tabs.
                  cat > ${local_zshrc} <<- 'EOF'
                	# vim:ft=zsh:
                	# Machine-local shell setup, sourced at the end of /etc/zshrc.
                	# Keep secrets out of this file: store them in the macOS
                	# keychain with `secret set <name>` and export a lookup, e.g.
                	#
                	#   export GITHUB_TOKEN="$(secret get github-token)"
                	EOF
                  chmod 600 ${local_zshrc}
                fi
              '';

              programs.zsh = {
                enable = true;
                # This will also add nix-zsh-completions to the systemPackages.
                # https://github.com/LnL7/nix-darwin/blob/58b905ea87674592aa84c37873e6c07bc3807aba/modules/programs/zsh/default.nix#L117
                enableCompletion = true;
                # Default is the value of enableCompletion but I want to handle it myself
                # https://github.com/LnL7/nix-darwin/blob/58b905ea87674592aa84c37873e6c07bc3807aba/modules/programs/zsh/default.nix#L76
                enableGlobalCompInit = false;
                enableBashCompletion = false;

                histSize = 10000000;
                histFile = "${"$"}{ZDOTDIR}/.zsh_history";

                ########################################################################
                # Instead of sourcing, I can read the files & save startiup time instead
                ########################################################################

                # zshenv
                shellInit = lib.concatStringsSep "\n" [
                  /* zsh */ ''
                    export LESS_TERMCAP_mb=$'\E[1;31m'   # Begins blinking.
                    export LESS_TERMCAP_md=$'\E[1;31m'   # Begins bold.
                    export LESS_TERMCAP_me=$'\E[0m'      # Ends mode.
                    export LESS_TERMCAP_se=$'\E[0m'      # Ends standout-mode.
                    export LESS_TERMCAP_so=$'\E[7m'      # Begins standout-mode.
                    # Ends underline.
                    export LESS_TERMCAP_ue=$'\E[0m' # spellchecker:disable-line
                    export LESS_TERMCAP_us=$'\E[1;32m'   # Begins underline.
                    # Remove path separator from WORDCHARS.
                    WORDCHARS=${"$"}{WORDCHARS//[\/]}


                    # Ensure path arrays do not contain duplicates.
                    typeset -gU cdpath fpath mailpath manpath path

                    ##############################################################
                    # PATH.
                    # (N-/): do not register if the directory does not exists
                    # (Nn[-1]-/)
                    #
                    #  N   : NULL_GLOB option (ignore path if the path does not match the glob)
                    #  n   : Sort the output
                    #  [-1]: Select the last item in the array
                    #  -   : follow the symbol links
                    #  /   : ignore files
                    #  t   : tail of the path
                    ##############################################################

                    path=(
                    	${"$"}{REX_BIN_DIR}
                    	${zdotdir}/bin
                    	${"$"}{HOME}/.local/bin(N-/)
                    	${"$"}path
                    	# For M1/2 machines
                    	/opt/homebrew/bin(N-/)
                    	/usr/local/{bin,sbin}
                    )

                    fpath+=(${inputs.zsh-completions}/src)
                  ''
                ];

                # zshrc
                interactiveShellInit = lib.concatStringsSep "\n" (
                  [
                    /* zsh */ ''
                      # Enable powerlevel10k instant prompt. Must run before any
                      # output or interactive setup so the cached prompt renders
                      # before the rest of zshrc finishes evaluating.
                      if [[ -r "${"$"}{XDG_CACHE_HOME:-${"$"}HOME/.cache}/p10k-instant-prompt-${"$"}{(%):-%n}.zsh" ]]; then
                        source "${"$"}{XDG_CACHE_HOME:-${"$"}HOME/.cache}/p10k-instant-prompt-${"$"}{(%):-%n}.zsh"
                      fi

                      ##############################################################
                      # Profiling.
                      ##############################################################

                      # Start profiling (uncomment when necessary)
                      #
                      # See: https://stackoverflow.com/a/4351664/2103996

                      # Per-command profiling:

                      # zmodload zsh/datetime
                      # setopt promptsubst
                      # PS4='+$EPOCHREALTIME %N:%i> '
                      # # More human readable
                      # PS4=$'%D{%S.%.} %N:%i> '
                      # exec 3>&2 2> startlog.$$
                      # setopt xtrace prompt_subst

                      # Per-function profiling:

                      # zmodload zsh/zprof

                      # This is not set by nix-darwin so I have to set it myself https://github.com/nix-darwin/nix-darwin/blob/e95de00a471d07435e0527ff4db092c84998698e/modules/programs/zsh/default.nix#L204-L208
                      export HISTFILESIZE=${"$"}HISTSIZE

                      # Keep zsh-only behavior and runtime-generated values in
                      # interactive startup so non-interactive shells inherit a
                      # smaller, static environment.
                      ${lib.toShellVars zshInteractiveLocalVars}
                      ${mkExportedShellVars zshInteractiveExportedVars}

                      # fzf ignores --popup outside tmux, and --border=none
                      # would then leave a full-screen finder with no frame.
                      if [[ -n ${"$"}{TMUX-} ]]; then
                        FZF_CTRL_T_OPTS+=" --popup=center,85%,85% --border=none"
                        FZF_ALT_C_OPTS+=" --popup=center,70%,70% --border=none"
                      else
                        FZF_CTRL_T_OPTS+=" --height=85%"
                        FZF_ALT_C_OPTS+=" --height=70%"
                      fi

                      autoload -U select-word-style
                      # only alphanumeric chars are considered WORDCHARS
                      select-word-style bash

                      # Rebuild zcompdump when fpath completion count changes (e.g. new package installed)
                      autoload -Uz compinit
                      if [[ -f "${"$"}{ZCOMPDUMP_PATH}" ]]; then
                        local dump_header
                        read -r dump_header < "${"$"}{ZCOMPDUMP_PATH}"
                        local dump_count=${"$"}{${"$"}{dump_header#\#files: }%%[[:space:]]*}
                        local -a comp_files=( ${"$"}{^fpath}/*(-.,@N) )
                        local current_count=${"$"}{#comp_files}
                        if [[ "${"$"}dump_count" == "${"$"}current_count" ]]; then
                          compinit -C -d "${"$"}{ZCOMPDUMP_PATH}"
                        else
                          compinit -d "${"$"}{ZCOMPDUMP_PATH}"
                        fi
                      else
                        compinit -d "${"$"}{ZCOMPDUMP_PATH}"
                      fi

                      # Compile zcompdump for faster loading
                      if [[ ! -f "${"$"}{ZCOMPDUMP_PATH}".zwc || "${"$"}{ZCOMPDUMP_PATH}" -nt "${"$"}{ZCOMPDUMP_PATH}".zwc ]]; then
                        zcompile "${"$"}ZCOMPDUMP_PATH"
                      fi

                      # Autocomplete the g script
                      if (( ${"$"}+commands[git] )); then
                        compdef g=git
                      fi

                      # Note that this will only ensure unique history if we supply a prefix
                      # before hitting "up" (ie. we perform a "search"). HIST_FIND_NO_DUPS
                      # won't prevent dupes from appearing when just hitting "up" without a
                      # prefix (ie. that's "zle up-line-or-history" and not classified as a
                      # "search"). So, we have HIST_IGNORE_DUPS to make life bearable for that
                      # case.
                      #
                      # https://superuser.com/a/1494647/322531
                      HISTORY_SUBSTRING_SEARCH_ENSURE_UNIQUE=1

                      # For speed:
                      # https://github.com/zsh-users/zsh-autosuggestions#disabling-automatic-widget-re-binding
                      ZSH_AUTOSUGGEST_MANUAL_REBIND=1
                      ZSH_AUTOSUGGEST_STRATEGY=(match_prev_cmd history completion)
                    ''
                  ]
                  ++ map builtins.readFile [
                    ../../../../config/zsh.d/zsh/config/options.zsh
                    ../../../../config/zsh.d/zsh/config/input.zsh
                    ../../../../config/zsh.d/zsh/config/completion.zsh
                    "${inputs.zsh-history-substring-search}/zsh-history-substring-search.zsh"
                  ]
                  ++ [
                    /* zsh */ ''
                      # bind UP and DOWN keys
                      bindkey '^[[A' history-substring-search-up
                      bindkey '^[[B' history-substring-search-down
                      # In vi mode
                      bindkey -M vicmd 'k' history-substring-search-up
                      bindkey -M vicmd 'j' history-substring-search-down

                      # Very slow chormas https://github.com/zdharma-continuum/fast-syntax-highlighting/issues/27
                      unset "FAST_HIGHLIGHT[chroma-whatis]" "FAST_HIGHLIGHT[chroma-man]"

                      # This breaks p10k instant prompt if I inline the file, but sourcing works fine
                      source "${pkgs.grc}/etc/grc.zsh"

                      source ${mkShellInit "fzf" "${lib.getExe pkgs.fzf} --zsh"}
                      source ${mkShellInit "jj-completion" "COMPLETE=zsh ${lib.getExe pkgs.jujutsu}"}
                      source ${mkShellInit "direnv" "${lib.getExe pkgs.direnv} hook zsh"}
                      # mise embeds HOME and PATH, so generate its activation at runtime.
                      # Without shims PATH only gets the tools active for the current
                      # directory; with them, every installed tool's shim shadows the nix
                      # binary and fails in directories with an untrusted mise.toml.
                      export MISE_ACTIVATE_SHIMS=false
                      eval "$(${lib.getExe pkgs.mise} activate zsh)"
                      source ${mkShellInit "zoxide" "${lib.getExe pkgs.zoxide} init zsh --hook pwd"}

                      # Gitstatus is sourced lazily by my_git only after a Git repo is detected.
                      typeset -g _MY_GIT_GITSTATUS_PLUGIN=${pkgs.zsh-powerlevel10k}/share/zsh-powerlevel10k/gitstatus/gitstatus.plugin.zsh
                    ''
                    (builtins.readFile ../../../../config/zsh.d/zsh/config/extras.zsh)
                    (builtins.readFile ../../../../config/zsh.d/.p10k.zsh)
                    ''
                      # Per machine config
                      if [ -f ${"$"}HOST_CONFIGS/zshrc ]; then
                      	source ${"$"}HOST_CONFIGS/zshrc
                      fi
                      #
                      # End profiling (uncomment when necessary)
                      #

                      # Per-command profiling:

                      # unsetopt xtrace
                      # exec 2>&3 3>&-

                      # Per-function profiling:

                      # zprof
                    ''
                  ]
                );

                promptInit = "source ${pkgs.zsh-powerlevel10k}/share/zsh-powerlevel10k/powerlevel10k.zsh-theme";
              };
            }
          ];
        };

      nixosModule =
        { pkgs, ... }:
        {
          imports = [ commonModule ];

          config = {
            environment = {
              systemPackages = with pkgs; [
                dwm
                dmenu
                xclip
              ];

              shellAliases = {
                chmod = "chmod --preserve-root -v";
                chown = "chown --preserve-root -v";
              };

              variables.BROWSER = "xdg-open";
            };

            programs.zsh = {
              autosuggestions.enable = true;
              syntaxHighlighting.enable = true;
            };
          };
        };

      darwinModule =
        {
          pkgs,
          lib,
          config,
          ...
        }:
        let
          inherit (config.home-manager.users."${config.my.username}") xdg;
        in
        {
          imports = [ commonModule ];

          config = {
            # terminal-notifier's nixpkgs source build fails: the current
            # cctools `ld` crashes at the link step. The Homebrew bottle is a
            # native arm64 binary prebuilt with Apple's real toolchain.
            homebrew.brews = [ "terminal-notifier" ];

            system.activationScripts.postActivation.text = lib.mkAfter ''
              if dscl . -read /Users/${config.my.username} UserShell | grep -qv "/run/current-system/sw/bin/zsh"; then
                echo ":: -> Changing Shell..."
                sudo dscl . -create /Users/${config.my.username} UserShell /run/current-system/sw/bin/zsh
              fi
            '';

            launchd.user.agents."maxfiles" = {
              serviceConfig = {
                ProgramArguments = [
                  "launchctl"
                  "limit"
                  "maxfiles"
                  "65536"
                  "65536"
                ];
                RunAtLoad = true;
                ServiceIPC = false;
              };
            };
            programs.zsh = {
              enableAutosuggestions = true;
              enableFastSyntaxHighlighting = true;
            };

            environment = {
              shellAliases = {
                emptytrash = "sudo rm -rfv /Volumes/*/.Trashes;sudo rm -rfv ~/.Trash";
                flushdns = "sudo killall -HUP mDNSResponder";
              };

              variables = {
                BROWSER = "open";
                LANG = "en_US.UTF-8";
                LC_TIME = "en_GB.UTF-8";
                NIX_SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
                XDG_CACHE_HOME = xdg.cacheHome;
                XDG_CONFIG_HOME = xdg.configHome;
                XDG_DATA_HOME = xdg.dataHome;
                XDG_STATE_HOME = xdg.stateHome;
              };

              systemPackages =
                with pkgs;
                [
                  openssl
                  gawk
                  gnused
                  coreutils
                  findutils
                  (pkgs.writeShellScriptBin "nixsw" ''
                    pushd "$DOTFILES"/ || exit
                    sudo \
                      NIX_SSL_CERT_FILE="${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt" \
                      SSL_CERT_FILE="${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt" \
                      GIT_SSL_CAINFO="${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt" \
                      HOMEBREW_GIT_PATH="/Library/Developer/CommandLineTools/usr/bin/git" \
                      darwin-rebuild switch --flake ".#${config.my.hostName}"
                    popd
                  '')
                ]
                ++ (lib.optional (stdenv.hostPlatform.system == "aarch64-darwin") lnav);
            };
          };
        };
    in
    {
      darwin = darwinModule;
      nixos = nixosModule;
      homeManager =
        {
          config,
          pkgs,
          myConfig,
          ...
        }:
        let
          dotfilesConfig = "${myConfig.dotfilesDir}/config";
        in
        {
          xdg.configFile =
            config.lib.file.mkOutOfStoreTree {
              source = ../../../../config/zsh.d/zsh/bin;
              sourceRoot = "${dotfilesConfig}/zsh.d/zsh/bin";
              targetRoot = "zsh/bin";
            }
            // {
              "zsh/.zshrc".text = "";
              "direnv/direnvrc".text = ''
                source ${pkgs.nix-direnv}/share/nix-direnv/direnvrc
                source ${config.xdg.configHome}/direnv/direnvrc.local
              '';
              "direnv/direnvrc.local".source =
                config.lib.file.mkOutOfStoreSymlink "${dotfilesConfig}/direnv/direnvrc";
            };

          home.file.".hushlogin".text = "";
          # zsh reads this only when ZDOTDIR is unset. That happens when Rex
          # resumes a program from a server started at login, whose launchd
          # environment has no ZDOTDIR to restore.
          home.file.".zshenv".text = ''
            export ZDOTDIR=${config.xdg.configHome}/zsh
          '';
        };
    };
in
{
  flake = {
    modules = {
      darwin.shell = module.darwin;
      nixos.shell = module.nixos;
      homeManager.shell = module.homeManager;
    };
  };
}
