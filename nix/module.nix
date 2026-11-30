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
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];

    # The system's graphics stack (Vulkan loader, /run/opengl-driver). The game itself uses the
    # package's patched RADV through VK_DRIVER_FILES; the system's Mesa is not changed.
    hardware.graphics.enable = lib.mkDefault true;

    # Controllers through SDL (DualSense/DualShock, Xbox pads): the udev rules for hidraw access.
    hardware.steam-hardware.enable = lib.mkDefault true;
  };
}
