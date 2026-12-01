# victory.exe, the runtime, built for Windows (x86_64-pc-windows-msvc) on Linux, as `valhalla/build.sh`
# does with cargo-xwin: Rust from rust-toolchain.toml, clang-cl/lld-link, and Microsoft's CRT and SDK
# (nixpkgs' windows.sdk; building it accepts Microsoft's licence, see docs/NIXOS.md).
{
  lib,
  stdenvNoCC,
  rustPlatform,
  rustToolchain,
  llvmPackages,
  windows-sdk,
  src,
  # "diag": diagnostics profile, scripted keys and frame generation (valhalla/build.sh's default).
  # "release": release profile with scripted keys, no frame generation (`valhalla/build.sh release`).
  profile ? "diag",
  # Code generation for x86-64-v3 (AVX2, FMA, BMI2), as xmem's own build.sh: the titles are Zen 2 code
  # and the runtime refuses CPUs without AVX2 anyway. null: plain x86-64, as cargo-xwin builds.
  cpuTarget ? "x86-64-v3",
  # The diag profile without LTO and with 16 code units links fast for development; for playing, give
  # it the release profile's code generation (thin LTO, one unit). Takes a few minutes longer to build.
  optimizeDiag ? true,
}:

assert lib.assertOneOf "profile" profile [
  "diag"
  "release"
];

let
  sdk = windows-sdk;
  target = "x86_64-pc-windows-msvc";
  envTarget = "x86_64_pc_windows_msvc";
  cargoArgs =
    if profile == "diag" then
      "--profile diag --features diagnostics"
    else
      "--release --features keys";
  includes = lib.concatMapStringsSep " " (d: "/imsvc ${d}") [
    "${sdk}/crt/include"
    "${sdk}/sdk/include/ucrt"
    "${sdk}/sdk/include/um"
    "${sdk}/sdk/include/shared"
  ];
  libdirs = [
    "${sdk}/crt/lib/x64"
    "${sdk}/sdk/lib/ucrt/x64"
    "${sdk}/sdk/lib/um/x64"
  ];
in
stdenvNoCC.mkDerivation {
  pname = "victory";
  version = "0.1.0-${profile}";
  inherit src;

  cargoDeps = rustPlatform.importCargoLock { lockFile = ../Cargo.lock; };

  strictDeps = true;

  nativeBuildInputs = [
    rustToolchain
    rustPlatform.cargoSetupHook
    llvmPackages.clang-unwrapped # clang-cl
    llvmPackages.lld # lld-link
    llvmPackages.llvm # llvm-lib, llvm-ml
  ];

  env = {
    CARGO_BUILD_TARGET = target;
    "CARGO_TARGET_${lib.toUpper envTarget}_LINKER" = "lld-link";
    "CARGO_TARGET_${lib.toUpper envTarget}_RUSTFLAGS" = lib.concatStringsSep " " (
      map (d: "-Clink-arg=/LIBPATH:${d}") libdirs
      ++ lib.optional (cpuTarget != null) "-Ctarget-cpu=${cpuTarget}"
    );
    "CC_${envTarget}" = "clang-cl";
    "CXX_${envTarget}" = "clang-cl";
    "AR_${envTarget}" = "llvm-lib";
    "ML_${envTarget}" = "llvm-ml -m64";
    "CFLAGS_${envTarget}" = "--target=${target} -Wno-unused-command-line-argument -fuse-ld=lld-link ${includes}";
    "CXXFLAGS_${envTarget}" = "--target=${target} -Wno-unused-command-line-argument -fuse-ld=lld-link ${includes}";
  }
  // lib.optionalAttrs (profile == "diag" && optimizeDiag) {
    CARGO_PROFILE_DIAG_LTO = "thin";
    CARGO_PROFILE_DIAG_CODEGEN_UNITS = "1";
  }
  // {
    # The policy marker in the sources (.victory-root) only concerns game data; nothing is written there.
    CARGO_TARGET_DIR = "target";
  };

  buildPhase = ''
    runHook preBuild
    cargo build --offline --locked -j $NIX_BUILD_CORES ${cargoArgs} -p victory --bins --target ${target}
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm644 target/${target}/${profile}/victory.exe $out/bin/victory.exe
    runHook postInstall
  '';

  dontFixup = true;

  meta = {
    description = "Valhalla-xmem's runtime (victory.exe, a Windows program run under Wine)";
    license = lib.licenses.gpl3Plus;
    platforms = [ "x86_64-linux" ];
  };
}
