# vkd3d-proton (Direct3D 12 on Vulkan) at the commit Valhalla-xmem was tested with, with
# patches/vkd3d.patch, cross-built for 64-bit Windows with MinGW (the same as `valhalla/build.sh drivers`).
# Call it from a MinGW package set (flake.nix does), so stdenv is the cross compiler.
{
  lib,
  stdenv,
  fetchFromGitHub,
  meson,
  ninja,
  glslang,
  wine,
  windows,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "vkd3d-proton-xmem";
  version = "3.0.1-unstable-71cae091";

  src = fetchFromGitHub {
    owner = "HansKristian-Work";
    repo = "vkd3d-proton";
    rev = "71cae091b06571e51446cf2a937f0b04c237c04d";
    fetchSubmodules = true;
    # The build stamps the git version into the DLLs; keep that, then drop .git (as nixpkgs does).
    deepClone = true;
    postFetch = ''
      cd $out
      mkdir -p .nixpkgs-auxfiles/
      git describe --always --exclude='*' --abbrev=15 --dirty=0 > .nixpkgs-auxfiles/vkd3d_build
      git describe --always --tags --dirty=+ > .nixpkgs-auxfiles/vkd3d_version
      find $out -name .git -print0 | xargs -0 rm -fr
    '';
    hash = "sha256-IJG3t8NFCGzAQ3wmOg2f98RJcianU2rGHsi4z9L8eqA=";
  };

  patches = [ ../patches/vkd3d.patch ];

  postPatch = ''
    substituteInPlace meson.build \
      --replace-fail "vkd3d_build = vcs_tag(" \
                     "vkd3d_build = vcs_tag( fallback : '$(cat .nixpkgs-auxfiles/vkd3d_build)'", \
      --replace-fail "vkd3d_version = vcs_tag(" \
                     "vkd3d_version = vcs_tag( fallback : '$(cat .nixpkgs-auxfiles/vkd3d_version)'",
  '';

  strictDeps = true;

  # widl (the IDL compiler) comes with Wine.
  nativeBuildInputs = [
    meson
    ninja
    glslang
    wine
  ];

  # vkd3d-proton links winpthreads statically (-lpthread).
  buildInputs = [ windows.pthreads ];

  mesonBuildType = "release";
  mesonFlags = [
    (lib.mesonBool "enable_tests" false)
    (lib.mesonBool "enable_extras" false)
  ];

  installPhase = ''
    runHook preInstall
    install -Dm644 libs/d3d12/d3d12.dll $out/lib/d3d12.dll
    install -Dm644 libs/d3d12core/d3d12core.dll $out/lib/d3d12core.dll
    runHook postInstall
  '';

  meta = {
    description = "vkd3d-proton with Valhalla-xmem's patch (64-bit Windows DLLs)";
    homepage = "https://github.com/HansKristian-Work/vkd3d-proton";
    license = lib.licenses.lgpl21Plus;
    platforms = lib.platforms.windows;
  };
})
