# The third-party Windows DLLs from the README's table, fetched at pinned versions and laid out as
# VALHALLA_HOME/dlls/ expects them:
#
#   dxgi.dll                 DXVK 3.1.1 release, x64/
#   d3dcompiler_47.dll       Microsoft's (from mozilla/fxc2, as xmem's setup.sh fetches it)
#   dxil.dll, dxcompiler.dll Microsoft DirectXShaderCompiler release, bin/x64/
#   fidelityfx/              AMD FidelityFX SDK v2.4.0 signedbin: the FSR upscaler and frame generation
#   fsr4/amdxcffx64.dll      AMD's FSR 4 driver part (the file xmem's setup.sh fetches)
#   fsr4/amdxc64.dll         Proton's bridge to it, copied from a Proton build (`proton`, default GE-Proton)
#
# These are not free software and are under their makers' licences; they are downloaded on your machine,
# never stored in this repository (docs/asset-policy.md).
{
  lib,
  stdenvNoCC,
  fetchurl,
  unzip,
  xz,
  # A Proton build (the steamcompattool output of nixpkgs' proton-ge-bin, or any folder with a Proton
  # layout) to take amdxc64.dll from; null leaves fsr4/amdxc64.dll out (FSR 4 then needs your own copy).
  proton ? null,
}:

let
  dxvk = fetchurl {
    url = "https://github.com/doitsujin/dxvk/releases/download/v3.1.1/dxvk-3.1.1.tar.gz";
    hash = "sha256-QFZbSnJKrcRDP6TgELSyORbZsfG67uZOFxhtuU9U5gg=";
  };
  d3dcompiler = fetchurl {
    url = "https://raw.githubusercontent.com/mozilla/fxc2/9aba9b11079303d5577e0e3eb455f4d00f3b5946/dll/d3dcompiler_47.dll";
    hash = "sha256-RDK70aOQh08/ClA9RcxI00arw6jAITwon0thW/DuhPM=";
  };
  dxc = fetchurl {
    url = "https://github.com/microsoft/DirectXShaderCompiler/releases/download/v1.9.2609/dxc_2026_09_29.zip";
    hash = "sha256-rTGx/IRDF10gT3emEf2z7y7EJ1m9wvEWc2jeJKSn5/E=";
  };
  ffxBase = "https://raw.githubusercontent.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/v2.4.0/Kits/FidelityFX/signedbin";
  ffxUpscaler = fetchurl {
    url = "${ffxBase}/amd_fidelityfx_upscaler_dx12.dll";
    hash = "sha256-qtT8zMspCEplX5pPn2E70iyMA/tKD4hAFIzGVDtMys4=";
  };
  ffxFramegen = fetchurl {
    url = "${ffxBase}/amd_fidelityfx_framegeneration_dx12.dll";
    hash = "sha256-5oQyUvWLA0Gg2A9qILwNhAZD7pW8SMIsrAh0U0RXe7Y=";
  };
  # Compressed with xz; the hash is the one of the unpacked DLL (setup.sh checks the same).
  amdxcffx64 = fetchurl {
    url = "https://loathingKernel.github.io/proton-upscalers/amdxcffx64_v4.1.1_398EA93C15D554EFB7ECE1F4CD057554.xz";
    downloadToTemp = true;
    nativeBuildInputs = [ xz ];
    postFetch = "xz -dc $downloadedFile > $out";
    hash = "sha256-Tn3DeuvqOpDj08xD4kyytUF2slNTFfINvmOzt8/Fax4=";
  };
in
stdenvNoCC.mkDerivation {
  pname = "valhalla-xmem-dlls";
  version = "1";

  dontUnpack = true;
  strictDeps = true;
  nativeBuildInputs = [ unzip ];

  installPhase = ''
    runHook preInstall
    mkdir -p $out/fidelityfx $out/fsr4
    tar -xzf ${dxvk} -O dxvk-3.1.1/x64/dxgi.dll > $out/dxgi.dll
    install -m644 ${d3dcompiler} $out/d3dcompiler_47.dll
    unzip -p ${dxc} 'bin?x64?dxil.dll' > $out/dxil.dll
    unzip -p ${dxc} 'bin?x64?dxcompiler.dll' > $out/dxcompiler.dll
    install -m644 ${ffxUpscaler} $out/fidelityfx/amd_fidelityfx_upscaler_dx12.dll
    install -m644 ${ffxFramegen} $out/fidelityfx/amd_fidelityfx_framegeneration_dx12.dll
    install -m644 ${amdxcffx64} $out/fsr4/amdxcffx64.dll
  ''
  + lib.optionalString (proton != null) ''
    bridge=$(find -L ${proton} -path '*/lib/wine/x86_64-windows/amdxc64.dll' -print -quit)
    if [ -z "$bridge" ]; then
      echo "amdxc64.dll is not in ${proton} (files/lib/wine/x86_64-windows/)"; exit 1
    fi
    install -m644 "$bridge" $out/fsr4/amdxc64.dll
  ''
  + ''
    for f in $out/*.dll $out/*/*.dll; do test -s "$f" || { echo "empty: $f"; exit 1; }; done
    runHook postInstall
  '';

  dontFixup = true;

  meta = {
    description = "Third-party Windows DLLs Valhalla-xmem needs (DXVK, Microsoft shader compilers, AMD FidelityFX/FSR 4)";
    license = with lib.licenses; [
      zlib # DXVK
      unfree # Microsoft and AMD binaries
    ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
  };
}
