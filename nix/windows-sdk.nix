# Microsoft's CRT and Windows SDK for victory.exe: nixpkgs' windows.sdk (xwin splat, crt/ and sdk/).
#
# nixpkgs pins the downloaded payloads by one hash (msvcSdk/hashes.json). With xwin 0.10.0 and the
# manifest below, the download (every payload checked by xwin against Microsoft's manifest, and the same
# on a second run) does not match that hash. This corrects it for exactly that manifest and xwin version;
# any other nixpkgs is used as it is.
{
  lib,
  path,
  windows,
  xwin,
}:

let
  manifest = path + "/pkgs/os-specific/windows/msvcSdk/manifest.json";
  verified = {
    manifestSha256 = "571df927aa85e58ecc7b63e42eee3a17c5d9c4d9edf26f8f1af9fa3da1d009f9";
    xwinVersion = "0.10.0";
    x86_64 = "sha256-LunjV2/FJQBNCb1dvkepGzCmH4c7JVAOmNM3tz6F0mk=";
  };
  matches =
    builtins.pathExists manifest
    && builtins.hashFile "sha256" manifest == verified.manifestSha256
    && xwin.version == verified.xwinVersion
    && windows.sdk.src.arch == "x86_64";
in
if matches then
  windows.sdk.overrideAttrs (old: {
    # Forcing the old hash first keeps nixpkgs' licence check (it throws unless
    # config.microsoftVisualStudioLicenseAccepted is set).
    src = old.src.overrideAttrs (src: {
      outputHash = builtins.seq src.outputHash verified.x86_64;
    });
  })
else
  windows.sdk
