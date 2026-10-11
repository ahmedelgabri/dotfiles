{ inputs, ... }:
{
  flake.overlays.default =
    _final: prev:
    {
      pragmatapro = prev.callPackage ../../pkgs/pragmatapro.nix { };
      hcron = prev.callPackage ../../pkgs/hcron.nix { };

      # Build only the CLI: the workspace also contains AI crates, and
      # the default octavo feature enables AI even without an explicit ai flag.
      atuin = prev.atuin.overrideAttrs {
        cargoBuildNoDefaultFeatures = true;
        cargoBuildFeatures = [
          "client"
          "daemon"
          "pty-proxy"
          "sync"
        ];
        cargoBuildFlags = [ "--package=atuin" ];
      };

      next-prayer = prev.callPackage ../../pkgs/next-prayer/next-prayer.nix { };
      zh = prev.callPackage ../../pkgs/zh/zh.nix { };
      mx = prev.callPackage ../../pkgs/mx/mx.nix { };

      # `zk index` walks the notebook without following symlinks, so notes in
      # a folder linked into the notebook are never indexed.
      # https://github.com/zk-org/zk/pull/769
      zk = prev.zk.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [ ../../pkgs/zk-follow-symlinks.patch ];
      });

      llm-agents = inputs.llm-agents.packages.${prev.stdenv.hostPlatform.system};

      inherit (inputs.gh-gfm-preview.packages.${prev.stdenv.hostPlatform.system}) gh-gfm-preview;
      inherit (inputs.git-wt.packages.${prev.stdenv.hostPlatform.system}) git-wt;
      inherit (inputs.jj-ws.packages.${prev.stdenv.hostPlatform.system}) jj-ws;
      inherit (inputs.ccpeek.packages.${prev.stdenv.hostPlatform.system}) ccpeek;
      nixfmt-rs = inputs.nixfmt-rs.packages.${prev.stdenv.hostPlatform.system}.default;
    }
    // prev.lib.optionalAttrs prev.stdenv.hostPlatform.isDarwin {
      # Clang 23 rejects the pointer types in the gitstatus fork of libgit2.
      # Remove when https://github.com/NixOS/nixpkgs/pull/609150 reaches our pin.
      gitstatus = prev.gitstatus.overrideAttrs (
        old:
        let
          romkatv_libgit2 = old.passthru.romkatv_libgit2.overrideAttrs (libgit2: {
            env = (libgit2.env or { }) // {
              NIX_CFLAGS_COMPILE = "-Wno-error=incompatible-pointer-types";
            };
          });
        in
        {
          buildInputs = map (
            dep: if dep.pname == "romkatv_libgit2" then romkatv_libgit2 else dep
          ) old.buildInputs;
          passthru = old.passthru // {
            inherit romkatv_libgit2;
          };
        }
      );
    };
}
