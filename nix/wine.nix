# Wine for Valhalla-xmem: plain (non-staging) WoW64 Wine, 11.23 or newer, as the README asks.
# nixpkgs' wineWow64Packages.unstable is used as soon as it is new enough (it then comes from the binary
# cache); until then its source is moved to 11.23 (built locally, about 20-40 minutes once).
{
  lib,
  fetchgit,
  wineWow64Packages,
  minVersion ? "11.23",
}:

let
  nixpkgsWine = wineWow64Packages.unstable;
in
if lib.versionAtLeast nixpkgsWine.version minVersion then
  nixpkgsWine
else
  nixpkgsWine.overrideAttrs (old: rec {
    version = "11.23";
    name = "${old.pname}-${version}";
    # The official mirror on GitHub (the same tree as https://dl.winehq.org/wine/source/11.x/).
    src = fetchgit {
      url = "https://github.com/wine-mirror/wine.git";
      tag = "wine-${version}";
      hash = "sha256-wXbHcbg6gArB9ZGz5fCuqstWlfru1FSH0g3FMRbTf/E=";
    };
  })
