# NixOS module: `programs.valhalla-xmem.enable = true;`
# Installs the launcher and the play script and switches on what they need from the system.
self:
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.valhalla-xmem;
  kernelHasNtsync = lib.versionAtLeast config.boot.kernelPackages.kernel.version "6.14";
in
{
  options.programs.valhalla-xmem = {
    enable = lib.mkEnableOption "Valhalla-xmem, an Xbox Series runtime under Wine for AMD graphics cards";

    package = lib.mkOption {
      type = lib.types.package;
      default = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
      defaultText = lib.literalExpression "valhalla-xmem.packages.\${system}.default";
      description = ''
        The Valhalla-xmem package. Build variants with the flake's `lib.mkValhalla`, or take the
        overlay's `pkgs.valhalla-xmem` to build against your system's nixpkgs.
      '';
    };

    ntsync = lib.mkOption {
      type = lib.types.bool;
      default = kernelHasNtsync;
      defaultText = lib.literalExpression "kernel 6.14 or newer";
      description = ''
        Load the kernel's NT synchronization driver (`ntsync`, Linux 6.14+) and let users open
        /dev/ntsync. Wine then waits on it instead of asking the wineserver, which is much cheaper for a
        title with many threads. Wine uses it by itself; play.sh writes in its log whether it did.
      '';
    };

    gamemode = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Install Feral GameMode (`programs.gamemode`). play.sh starts the game through `gamemoderun`
        when it is there: the CPU governor goes to performance while the game runs. `GAMEMODE=0` starts
        a run without it.
      '';
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        environment.systemPackages = [ cfg.package ];

        # The system's graphics stack (Vulkan loader, /run/opengl-driver). The game itself uses the
        # package's patched RADV through VK_DRIVER_FILES; the system's Mesa is not changed.
        hardware.graphics.enable = lib.mkDefault true;

        # Controllers through SDL (DualSense/DualShock, Xbox pads): the udev rules for hidraw access.
        hardware.steam-hardware.enable = lib.mkDefault true;
      }

      (lib.mkIf cfg.ntsync {
        assertions = [
          {
            assertion = kernelHasNtsync;
            message = "programs.valhalla-xmem.ntsync needs Linux 6.14 or newer (boot.kernelPackages).";
          }
        ];
        boot.kernelModules = [ "ntsync" ];
        # Any user may open it: every open gets its own objects, nothing is shared between users.
        services.udev.extraRules = ''
          KERNEL=="ntsync", MODE="0666"
        '';
      })

      (lib.mkIf cfg.gamemode {
        programs.gamemode.enable = lib.mkDefault true;
      })
    ]
  );
}
