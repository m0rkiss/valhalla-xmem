# Valhalla-xmem as one package: the launcher (`valhalla-xmem`) and the play script
# (`valhalla-xmem-play`), wired to the Nix-built pieces:
#   victory.exe, the patched RADV, the patched vkd3d-proton, Wine >= 11.23 and the third-party DLLs.
# Everything that is written (Wine prefix, caches, saves, logs, game-dir.txt) goes to VALHALLA_HOME,
# by default ${XDG_DATA_HOME:-~/.local/share}/valhalla-xmem.
{
  lib,
  stdenv,
  makeShellWrapper,
  makeDesktopItem,
  copyDesktopItems,
  qt6,
  python3,
  bash,
  coreutils,
  diffutils,
  gnused,
  gnugrep,
  procps,
  pciutils,
  xdg-utils,
  src,
  victory,
  mesa-radv-xmem,
  vkd3d-proton-xmem,
  wine,
  dlls,
}:

let
  python = python3.withPackages (ps: [ ps.pyside6 ]);
  runtimePath = lib.makeBinPath [
    bash
    coreutils
    diffutils
    gnused
    gnugrep
    procps
    pciutils
    xdg-utils
    wine
  ];
  # The same environment for the launcher and for play.sh (the launcher starts play.sh).
  envArgs = [
    "--prefix PATH : ${runtimePath}"
    ''--run 'export VALHALLA_HOME="''${VALHALLA_HOME:-''${XDG_DATA_HOME:-$HOME/.local/share}/valhalla-xmem}"' ''
    "--set-default WINE_BIN ${wine}/bin/wine"
    "--set-default WINESERVER_BIN ${wine}/bin/wineserver"
    "--set-default VALHALLA_EXE ${victory}/bin/victory.exe"
    "--set-default VALHALLA_MESA_LIB ${mesa-radv-xmem}/lib/libvulkan_radeon.so"
    "--set-default VALHALLA_VKD3D_DIR ${vkd3d-proton-xmem}/lib"
    # Your own VALHALLA_HOME/dlls/ wins, if you made one; else the packaged DLLs.
    ''--run '[ -n "''${VALHALLA_DLLS:-}" ] || [ -d "$VALHALLA_HOME/dlls" ] || export VALHALLA_DLLS=${dlls}' ''
  ];
in
stdenv.mkDerivation {
  pname = "valhalla-xmem";
  version = "0.1.0";
  inherit src;

  strictDeps = true;
  dontBuild = true;
  dontWrapQtApps = true;

  nativeBuildInputs = [
    makeShellWrapper
    copyDesktopItems
    qt6.wrapQtAppsHook
  ];
  buildInputs = [
    qt6.qtbase
    qt6.qtwayland
    bash
  ];

  installPhase = ''
    runHook preInstall
    share=$out/share/valhalla-xmem
    install -Dm755 valhalla/play.sh $share/valhalla/play.sh
    install -Dm644 valhalla/launcher/valhalla.py $share/valhalla/launcher/valhalla.py
    install -Dm644 -t $share/doc README.md INSTALL.md docs/NIXOS.md docs/asset-policy.md LICENSE
    patchShebangs --host $share/valhalla/play.sh
    runHook postInstall
  '';

  # Shell wrappers (not the binary ones wrapQtAppsHook brings): they need --run.
  postFixup = ''
    makeShellWrapper $share/valhalla/play.sh $out/bin/valhalla-xmem-play ${lib.concatStringsSep " " envArgs}
    makeShellWrapper ${python}/bin/python3 $out/bin/valhalla-xmem \
      --add-flags $share/valhalla/launcher/valhalla.py \
      "''${qtWrapperArgs[@]}" \
      ${lib.concatStringsSep " " envArgs}
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "valhalla-xmem";
      desktopName = "Valhalla-xmem";
      comment = "Xbox Series runtime launcher (Wine, AMD)";
      exec = "valhalla-xmem";
      icon = "applications-games";
      categories = [
        "Game"
        "Emulator"
      ];
    })
  ];

  passthru = {
    inherit
      victory
      mesa-radv-xmem
      vkd3d-proton-xmem
      wine
      dlls
      ;
  };

  meta = {
    description = "Xbox Series runtime for PCs under Wine with AMD unified memory (VIctory fork)";
    longDescription = ''
      Runs your own dump of a title you own. Needs an AMD graphics card with resizable BAR,
      and 32 GB of RAM. See docs/NIXOS.md.
    '';
    license = lib.licenses.gpl3Plus;
    mainProgram = "valhalla-xmem";
    platforms = [ "x86_64-linux" ];
  };
}
