# The patched RADV (Mesa's Vulkan driver for AMD cards) from patches/mesa.patch: the title's memory is
# mapped straight into the GPU. Only RADV is built; it is used by the game alone through VK_DRIVER_FILES
# (valhalla/play.sh), the system's Mesa is not touched. Same options as `valhalla/build.sh drivers`.
{
  lib,
  stdenv,
  fetchFromGitLab,
  meson,
  ninja,
  pkg-config,
  python3,
  glslang,
  bison,
  flex,
  libdrm,
  wayland,
  wayland-protocols,
  wayland-scanner,
  libX11,
  libxcb,
  libXext,
  libXrandr,
  libxshmfence,
  libXxf86vm,
  libdisplay-info,
  expat,
  zstd,
  zlib,
  elfutils,
  udev,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "mesa-radv-xmem";
  version = "26.3.1";

  # The same source as nixpkgs' mesa 26.3.1, so it comes from the binary cache.
  src = fetchFromGitLab {
    domain = "gitlab.freedesktop.org";
    owner = "mesa";
    repo = "mesa";
    rev = "mesa-${finalAttrs.version}";
    hash = "sha256-wOftyyAhQT/gtCZrmVPnqkSPvUKJlSExTe0++5MZj44=";
  };

  patches = [ ../patches/mesa.patch ];

  strictDeps = true;

  depsBuildBuild = [ pkg-config ];

  nativeBuildInputs = [
    meson
    ninja
    pkg-config
    (python3.withPackages (
      ps: with ps; [
        mako
        packaging
        pyyaml
      ]
    ))
    glslang
    bison
    flex
    wayland-scanner
  ];

  buildInputs = [
    libdrm
    wayland
    wayland-protocols
    libX11
    libxcb
    libXext
    libXrandr
    libxshmfence
    libXxf86vm
    libdisplay-info
    expat
    zstd
    zlib
    elfutils
    udev
  ];

  # Meson defaults for "auto" features, as `valhalla/build.sh drivers` (nixpkgs forces them on).
  mesonAutoFeatures = "auto";
  mesonBuildType = "release";

  mesonFlags = [
    (lib.mesonBool "b_ndebug" true)
    (lib.mesonOption "vulkan-drivers" "amd")
    (lib.mesonOption "gallium-drivers" "")
    (lib.mesonOption "platforms" "x11,wayland")
    (lib.mesonEnable "llvm" false)
    (lib.mesonEnable "gles1" false)
    (lib.mesonEnable "gles2" false)
    (lib.mesonBool "opengl" false)
    (lib.mesonEnable "gbm" false)
    (lib.mesonEnable "glx" false)
    (lib.mesonEnable "egl" false)
    (lib.mesonOption "video-codecs" "")
    (lib.mesonOption "vulkan-layers" "")
    (lib.mesonOption "tools" "")
  ];

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    test -f $out/lib/libvulkan_radeon.so
    # The patch is in: the unified-memory entry points are in the driver.
    grep -q RADV_LAZY_L2_WRITEBACK $out/lib/libvulkan_radeon.so
    runHook postInstallCheck
  '';

  meta = {
    description = "RADV from Mesa ${finalAttrs.version} with Valhalla-xmem's unified-memory patch";
    homepage = "https://mesa3d.org/";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
  };
})
