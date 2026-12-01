{
  description = "Valhalla-xmem: an Xbox Series runtime under Wine for AMD graphics cards (VIctory fork)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # The Rust toolchain from rust-toolchain.toml, with the Windows (MSVC) target's standard library.
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      rust-overlay,
    }:
    let
      lib = nixpkgs.lib;
      systems = [ "x86_64-linux" ];
      forAllSystems = f: lib.genAttrs systems (system: f system);

      # The flake's own package set. Building victory.exe needs Microsoft's CRT and Windows SDK
      # (nixpkgs' windows.sdk), and the runtime needs Microsoft's and AMD's DLLs: using this flake's
      # packages means accepting those licences, as cargo-xwin and setup.sh do (docs/NIXOS.md).
      pkgsFor =
        system:
        import nixpkgs {
          inherit system;
          config = {
            microsoftVisualStudioLicenseAccepted = true;
            allowUnfreePredicate =
              pkg:
              builtins.elem (lib.getName pkg) [
                "win-sdk"
                "xwin-fetch-msvc"
                "valhalla-xmem-dlls"
              ];
          };
        };

      # The source, without the files that do not change the build (docs, Nix files, scripts).
      cargoSrc = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.unions [
          ./Cargo.toml
          ./Cargo.lock
          ./.cargo
          ./rust-toolchain.toml
          ./crates
          ./apps
          ./xtask
          ./config
          ./victory.example.toml
          ./.victory-root
        ];
      };
      scriptSrc = lib.fileset.toSource {
        root = ./.;
        fileset = lib.fileset.unions [
          ./valhalla/play.sh
          ./valhalla/launcher/valhalla.py
          ./README.md
          ./INSTALL.md
          ./LICENSE
          ./docs/NIXOS.md
          ./docs/asset-policy.md
        ];
      };

      # Every piece, built against a given nixpkgs (`pkgs`). Options:
      #   profile        "diag" (default: diagnostics build with frame generation) or "release"
      #   cpuTarget      "x86-64-v3" (default; AVX2, which the titles need anyway) or null (plain x86-64)
      #   optimizeDiag   build the diag profile with release code generation (thin LTO, default true)
      #   fsr4Bridge     take fsr4/amdxc64.dll from nixpkgs' GE-Proton (default true; a large download
      #                  once, but no Steam needed). false: FSR 4 needs VALHALLA_HOME/dlls (docs/NIXOS.md)
      #   wine           any Wine >= 11.23 (default: nixpkgs' wineWow64Packages.unstable, moved to 11.23
      #                  until nixpkgs has it)
      mkValhalla =
        {
          pkgs,
          profile ? "diag",
          cpuTarget ? "x86-64-v3",
          optimizeDiag ? true,
          fsr4Bridge ? true,
          wine ? null,
        }:
        let
          rustToolchain = (rust-overlay.lib.mkRustBin { } pkgs).fromRustupToolchainFile ./rust-toolchain.toml;
          # MinGW with the win32 thread model (no winpthread DLL to carry), as nixpkgs builds DXVK.
          pkgsMingw = pkgs.pkgsCross.mingw-msvcrt-x86_64.appendOverlays [ (_: _: { threads = null; }) ];
        in
        rec {
          wine' = if wine != null then wine else pkgs.callPackage ./nix/wine.nix { };
          mesa-radv-xmem = pkgs.callPackage ./nix/mesa-radv-xmem.nix { };
          # widl comes from a native Wine (any version; the small stable build from the cache).
          vkd3d-proton-xmem = pkgsMingw.callPackage ./nix/vkd3d-proton-xmem.nix { wine = pkgs.wine; };
          victory = pkgs.callPackage ./nix/victory.nix {
            inherit
              rustToolchain
              profile
              cpuTarget
              optimizeDiag
              ;
            windows-sdk = pkgs.callPackage ./nix/windows-sdk.nix { };
            src = cargoSrc;
          };
          dlls = pkgs.callPackage ./nix/dlls.nix {
            proton = if fsr4Bridge then pkgs.proton-ge-bin.steamcompattool else null;
          };
          valhalla-xmem = pkgs.callPackage ./nix/package.nix {
            inherit
              victory
              mesa-radv-xmem
              vkd3d-proton-xmem
              dlls
              ;
            wine = wine';
            src = scriptSrc;
          };
          inherit rustToolchain;
        };
    in
    {
      lib = { inherit mkValhalla; };

      packages = forAllSystems (
        system:
        let
          v = mkValhalla { pkgs = pkgsFor system; };
          release = mkValhalla {
            pkgs = pkgsFor system;
            profile = "release";
          };
        in
        {
          default = v.valhalla-xmem;
          inherit (v)
            valhalla-xmem
            victory
            mesa-radv-xmem
            vkd3d-proton-xmem
            dlls
            ;
          wine = v.wine';
          valhalla-xmem-release = release.valhalla-xmem;
        }
      );

      # pkgs.valhalla-xmem built against your system's nixpkgs. Your configuration must then accept
      # the licences itself: nixpkgs.config.microsoftVisualStudioLicenseAccepted = true, and allow the
      # unfree packages "win-sdk", "xwin-fetch-msvc" and "valhalla-xmem-dlls".
      overlays.default = final: _prev: {
        valhalla-xmem = (mkValhalla { pkgs = final; }).valhalla-xmem;
      };

      nixosModules.default = import ./nix/module.nix self;
      nixosModules.valhalla-xmem = self.nixosModules.default;

      apps = forAllSystems (system: {
        default = {
          type = "app";
          program = lib.getExe self.packages.${system}.default;
        };
        play = {
          type = "app";
          program = "${self.packages.${system}.default}/bin/valhalla-xmem-play";
        };
      });

      # `nix develop`: everything valhalla/build.sh, valhalla/play.sh, the launcher and cargo need.
      devShells = forAllSystems (
        system:
        let
          pkgs = pkgsFor system;
          v = mkValhalla { inherit pkgs; };
          mingw = pkgs.pkgsCross.mingw-msvcrt-x86_64.buildPackages;
        in
        {
          default = pkgs.mkShell {
            inputsFrom = [ v.mesa-radv-xmem ];
            packages = [
              v.rustToolchain
              pkgs.cargo-xwin
              pkgs.llvmPackages.clang-unwrapped # clang-cl for cargo-xwin
              pkgs.llvmPackages.lld
              pkgs.llvmPackages.llvm
              mingw.gcc # x86_64-w64-mingw32-gcc/-strip (vkd3d-proton)
              v.wine' # wine, wineserver, widl
              pkgs.git
              pkgs.curl
              pkgs.spirv-tools
              pkgs.procps
              pkgs.pciutils
              (pkgs.python3.withPackages (
                ps: with ps; [
                  pyside6
                  mako
                  packaging
                  pyyaml
                ]
              ))
            ];
            # valhalla/play.sh and the launcher look for Wine here (there is no /usr/bin/wine on NixOS).
            WINE_BIN = "${v.wine'}/bin/wine";
            WINESERVER_BIN = "${v.wine'}/bin/wineserver";
            # The PySide6 launcher finds Qt's platform plugins (Wayland and X11).
            QT_PLUGIN_PATH = "${pkgs.qt6.qtbase}/${pkgs.qt6.qtbase.qtPluginPrefix}:${pkgs.qt6.qtwayland}/${pkgs.qt6.qtbase.qtPluginPrefix}";
            shellHook = ''
              echo "Valhalla-xmem dev shell: valhalla/build.sh drivers, valhalla/build.sh, valhalla/play.sh"
              echo "(the packaged build: nix build; see docs/NIXOS.md)"
            '';
          };
        }
      );

      formatter = forAllSystems (system: (pkgsFor system).nixfmt-tree);
    };
}
