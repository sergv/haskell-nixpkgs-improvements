{
  description = "Useful additions to nixpkgs-contained ghcs";

  inputs = {
    nixpkgs = {
      url = "flake:nixpkgs";
    };

    nixpkgs-unstable = {
      url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    };

    haskellNix = {
      url = "github:input-output-hk/haskell.nix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.nixpkgs-unstable.follows = "nixpkgs-unstable";
    };

    nixpkgs-18-09 = {
      url = "tarball+https://github.com/NixOS/nixpkgs/archive/a7e559a5504572008567383c3dc8e142fa7a8633.tar.gz";
      flake = false;
    };

    nixpkgs-19-09 = {
      url = "tarball+https://github.com/NixOS/nixpkgs/archive/75f4ba05c63be3f147bcc2f7bd4ba1f029cedcb1.tar.gz";
      flake = false;
    };

    nixpkgs-20-03 = {
      url = "nixpkgs/nixos-20.03";
    };

    nixpkgs-20-09 = {
      url = "nixpkgs/nixos-20.09";
    };

    nixpkgs-22-11 = {
      url = "nixpkgs/nixos-22.11";
    };

    nixpkgs-23-11 = {
      url = "nixpkgs/nixos-23.11";
    };

    cabal = {
      url = "github:sergv/cabal?ref=dev";
      flake = false;
    };

    doctest = {
      url = "github:sergv/doctest?ref=master";
      flake = false;
    };

    fast-tags = {
      url = "github:sergv/fast-tags";
      flake = false;
    };

    faster-richer-tags = {
      url = "github:sergv/faster-richer-tags";
      flake = false;
    };

    eventlog2html = {
      url = "github:sergv/eventlog2html";
      flake = false;
    };

  };

  outputs =
    inputs@
    { self
    , nixpkgs
    , nixpkgs-unstable
    , haskellNix

    , nixpkgs-18-09
    , nixpkgs-19-09
    , nixpkgs-20-03
    , nixpkgs-20-09
    , nixpkgs-22-11
    , nixpkgs-23-11

    , cabal
    , doctest
    , fast-tags
    , faster-richer-tags
    , eventlog2html

    , ...
    }:
    let systems = ["x86_64-linux" "i686-linux" "aarch64-linux" "aarch64-darwin"];
        forEachSystem = nixpkgs.lib.genAttrs systems;

        mkHUtils = pkgs: import ./haskell-utils.nix { hlib = pkgs.haskell.lib; lib = pkgs.lib; };

        # No point to have this as on overlay - let internal ghcs within /nix/store not have
        # unit ids - we won’t be exposing them to the user so there’s no harm.
        #
        # However, lets build internal tools with the same ghc that’s being exposed to the user.
        enable-ghc-unit-ids-overlay = final: prev:
          let hutils = mkHUtils final;
          in {
            haskell = prev.haskell // {
              compiler =
                builtins.mapAttrs (_: hutils.enable-unit-ids-for-newer-ghc) prev.haskell.compiler // {
                  native-bignum =
                    builtins.mapAttrs
                      (_: hutils.enable-unit-ids-for-newer-ghc)
                      prev.haskell.compiler.native-bignum;
                };
            };
          };

        smaller-haskell-overlay = final: prev:
          let hutils = mkHUtils final;
          in {
            haskellPackages = hutils.fixedExtend (hutils.smaller-hpkgs prev.haskell.packages.native-bignum.ghc967) (_: prev2: {
              # Make everything smaller at the core by altering arguments to mkDerivation.
              # This is hacky but is needed because Isabelle’s naproche dependency cannot
              # be coerced to not do e.g. profiling by standard Haskell infrastructure
              # because it’s not a Haskell package so hlib.disableLibraryProfiling
              # doesn’t work.
              mkDerivation = x: prev2.mkDerivation (x // {
                doHaddock                 = false;
                enableLibraryProfiling    = false;
                enableExecutableProfiling = false;
                # enableSharedExecutables   = false;
                # enableSharedLibraries     = false;
              });
            });

            haskell = prev.haskell // {
              packages = builtins.mapAttrs (_: hutils.smaller-hpkgs-no-ghc) prev.haskell.packages // {
                native-bignum = builtins.mapAttrs (_: hutils.smaller-hpkgs-no-ghc) prev.haskell.packages.native-bignum;
              };
            };
          };

        # Tests of these packages fail, presumable because of -march.
        disable-problematic-haskell-crypto-pkgs-checks = hlib: prev: prev2: {
          cryptonite              = hlib.dontCheck prev2.cryptonite;
          crypton                 = hlib.dontCheck prev2.crypton;
          # x509-validation         = hlib.dontCheck prev2.x509-validation;
          crypton-x509-validation = hlib.dontCheck prev2.crypton-x509-validation;
          tls                     = hlib.dontCheck prev2.tls;
        };

        temporarily-disable-problematic-haskell-pkgs-checks = hlib: prev: prev2: {
          # Fails on GHC 9.6.4, should work on others
          unicode-data = hlib.dontCheck prev2.unicode-data;
        };

        haskell-disable-checks-overlay = final: prev:
          let hutils = mkHUtils final;
              hlib   = final.haskell.lib;
          in {

            haskellPackages =
              hutils.fixedExtend
                prev.haskellPackages
                (_: prev2:
                  temporarily-disable-problematic-haskell-pkgs-checks hlib prev prev2 //
                  disable-problematic-haskell-crypto-pkgs-checks hlib prev prev2);

            haskell = prev.haskell // {
              packages = prev.haskell.packages // {
                # Doesn’t work: overwrites changes made by ‘smaller-haskell-overlay’.
                # ghc962 = prev.haskell.packages.ghc962.override {
                #   overrides = _: prev2: {
                #     x509-validation = hlib.dontCheck prev2.x509-validation;
                #   };
                # };

                # ghc94 = hutils.fixedExtend prev.haskell.packages.ghc94 (_: prev2: {
                #   x509-validation = hlib.dontCheck prev2.x509-validation;
                # });

                # ghc947 = hutils.fixedExtend prev.haskell.packages.ghc947 (_: prev2: {
                #   x509-validation = hlib.dontCheck prev2.x509-validation;
                # });

                # ghc964 = hutils.fixedExtend prev.haskell.packages.ghc964 (_: prev2: temporarily-disable-problematic-haskell-pkgs-checks hlib prev prev2 // disable-problematic-haskell-crypto-pkgs-checks prev prev2);
                ghc965 =
                  hutils.fixedExtend
                    prev.haskell.packages.ghc965
                    (_: prev2:
                      temporarily-disable-problematic-haskell-pkgs-checks hlib prev prev2 //
                      disable-problematic-haskell-crypto-pkgs-checks hlib prev prev2);
                ghc966 =
                  hutils.fixedExtend
                    prev.haskell.packages.ghc966
                    (_: prev2:
                      temporarily-disable-problematic-haskell-pkgs-checks hlib prev prev2 //
                      disable-problematic-haskell-crypto-pkgs-checks hlib prev prev2);
                ghc967 =
                  hutils.fixedExtend
                    prev.haskell.packages.ghc967
                    (_: prev2:
                      temporarily-disable-problematic-haskell-pkgs-checks hlib prev prev2 //
                      disable-problematic-haskell-crypto-pkgs-checks hlib prev prev2);
              };
            };
          };

        # fixes-overlay = final: prev:
        #   let hlib = final.haskell.lib;
        #   in {
        #     # To avoid infinite recursion
        #     cabal2nix-unwrapped = final.cabal2nix-unwrapped-orig;
        #   };
        #
        # preserve-orig-cabal2nix-overlay = final: prev:
        #   {
        #     # To avoid infinite recursion
        #     # cabal2nix-unwrapped-orig = prev.cabal2nix-unwrapped; #final.haskell.packages.native-bignum.ghc967.cabal2nix;
        #     cabal2nix-unwrapped-orig = prev.haskell.packages.native-bignum.ghc967.cabal2nix;
        #   };

        # Remove dependency on mcfgthreads mingw library. If we keep it
        # then cross-compiling cabal will have a hard time building network
        # packge because it will try to link executables to see whether all
        # libraries are available but without properly passed mcfgthreads
        # the linking will fail.
        use-win32-thread-model-overlay = final: prev: {
          threadsCross = {
            model   = "win32";
            package = null;
          };
        };

        host-overlay = nixpkgs.lib.composeManyExtensions [
          # fixes-overlay
          # haskell-disable-checks-overlay
          # smaller-haskell-overlay
          enable-ghc-unit-ids-overlay
          # preserve-orig-cabal2nix-overlay
        ];
    in {

      lib = {

        mk-haskell-utils = pkgs: mkHUtils pkgs;

        prepare-haskell-tools-pkgs = { pkgs-pristine, pkgs, overlays }:
          let
            use-vanilla-cabal2nix-overlay = new: old: {
              # cabal2nix           = pkgs-pristine.cabal2nix;
              # cabal2nix-unwrapped = pkgs-pristine.cabal2nix-unwrapped;
              # cabal2nix           = pkgs-pristine.haskell.packages.native-bignum.ghc9124.cabal2nix;
              #
              # Need to have cabal2nix linked against latest Cabal
              # libary so that it will be able to parse as many cabal
              # file version as possible (e.g. hoosk got introduced in
              # 3.14 and cabal from GHC 9.10 cannot deal with them
              # because it uses Cabal-3.12 there).
              #
              # Try to stick to compiler we’re already using elsewhere to avoid need to
              # downloading whole compiler just to build this executable.
              cabal2nix-unwrapped = pkgs-pristine.haskell.packages.native-bignum.ghc914.cabal2nix;
            };
          in
          pkgs.appendOverlays (overlays ++ [ use-vanilla-cabal2nix-overlay ]);

        # Expects to receive packages with corresponding overlays in this flake applied.
        # Other overlays may be applied as well.
        mk-haskell-tools =
          { system,
            vanilla-pkgs,
            cross-win-pkgs ? null
          }:

          # nixpkgs-18-09 = builtins.fetchTarball {
          #   url    = "https://github.com/NixOS/nixpkgs/archive/a7e559a5504572008567383c3dc8e142fa7a8633.tar.gz";
          #   sha256 = "sha256:16j95q58kkc69lfgpjkj76gw5sx8rcxwi3civm0mlfaxxyw9gzp6";
          # };
          #
          # nixpkgs-19-09 = builtins.fetchTarball {
          #   url    = "https://github.com/NixOS/nixpkgs/archive/75f4ba05c63be3f147bcc2f7bd4ba1f029cedcb1.tar.gz";
          #   sha256 = "sha256:157c64220lf825ll4c0cxsdwg7cxqdx4z559fdp7kpz0g6p8fhhr";
          # };
          #
          # nixpkgs-18-09 = builtins.fetchGit {
          #   # Descriptive name to make the store path easier to identify
          #   name = "nixos-nixos-18.09";
          #   url = "https://github.com/NixOS/nixpkgs/";
          #   # Commit hash for nixos-unstable as of 2018-09-12
          #   # git ls-remote https://github.com/nixos/nixpkgs nixos-unstable
          #   ref = "refs/heads/nixos-18.09";
          #   rev = "a7e559a5504572008567383c3dc8e142fa7a8633";
          # };
          #
          # nixpkgs-19-09 = builtins.fetchGit {
          #   name = "nixos-nixos-19.09";
          #   url = "https://github.com/NixOS/nixpkgs/";
          #   ref = "refs/heads/nixos-19.09";
          #   rev = "75f4ba05c63be3f147bcc2f7bd4ba1f029cedcb1";
          # };

          let pinned-pkgs = {
                nixpkgs-18-09 = import nixpkgs-18-09 { inherit system; };
                nixpkgs-19-09 = import nixpkgs-19-09 { inherit system; };
                nixpkgs-20-03 = import nixpkgs-20-03 { inherit system; };
                nixpkgs-20-09 = nixpkgs-20-09.legacyPackages."${system}";
                nixpkgs-22-11 = nixpkgs-22-11.legacyPackages."${system}";
                nixpkgs-23-11 = nixpkgs-23-11.legacyPackages."${system}";
              };
          in
          import ./haskell.nix {
            inherit pinned-pkgs;
            hutils         = mkHUtils vanilla-pkgs;
            pkgs           = vanilla-pkgs;
            pkgs-cross-win = cross-win-pkgs;
            is-32-bits     = system == "i686-linux";
            sources        = {
              inherit
                cabal
                doctest
                fast-tags
                faster-richer-tags
                eventlog2html;
            };
          };
      };

      # (builtins.getFlake "path:/path/to/directory").packages.x86_64-linux.default

      config = {
        host = {
          allowBroken = true;
        };
        cross-win = haskellNix.config;
      };

      overlays = {
        host      = host-overlay;
        cross-win =
          nixpkgs.lib.composeManyExtensions [
            use-win32-thread-model-overlay
            haskellNix.overlay
            host-overlay
          ];
      };

      checks = forEachSystem (
        system:
        let
          pkgs    = nixpkgs.legacyPackages."${system}";
          derived = self.lib.mk-haskell-tools {
            inherit system;
            vanilla-pkgs = pkgs;
          };
        in
        {
          default = pkgs.symlinkJoin {
            name  = "check-haskell-nixpkgs-improvements-default";
            paths = builtins.attrValues derived.tools ++ [derived.ghc.host.default derived.haskell-package-sets.host.ghc914-pie-debug.ghc];
          };
        }
      );

      packages = forEachSystem (system:
        let
          # pkgs = import nixpkgs {
          #   inherit system;
          #   config = self.config.host;
          #   overlays = [ self.overlays.host ];
          # };
          # pkgs = nixpkgs.legacyPackages."${system}";
          pkgs0 = nixpkgs.legacyPackages."${system}";
          pkgs  = self.lib.prepare-haskell-tools-pkgs {
            pkgs-pristine = pkgs0;
            pkgs          = pkgs0;
            overlays      = [];
          };
          derived = self.lib.mk-haskell-tools {
            inherit system;
            vanilla-pkgs = pkgs;
          };
        in
        pkgs.lib.attrsets.unionOfDisjoint
          derived.ghc.host
          derived.tools
      );

      haskell-package-sets = forEachSystem (system:
        let
          # pkgs = import nixpkgs {
          #   inherit system;
          #   config = self.config.host;
          #   overlays = [ self.overlays.host ];
          # };
          pkgs    = nixpkgs.legacyPackages."${system}";
          derived = self.lib.mk-haskell-tools {
            inherit system;
            vanilla-pkgs = pkgs;
          };
        in
        derived.haskell-package-sets
      );

    };
}
