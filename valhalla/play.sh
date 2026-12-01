#!/bin/bash
# Play with Valhalla-xmem.
#   valhalla/play.sh                       1920x1080, no upscaler, ray tracing off
#   XOUT=2560x1440 valhalla/play.sh        another output size
#   FSR=1 valhalla/play.sh                 AMD FSR 4 Quality (VICTORY_FFX_SCALE=0.5 for Performance)
#   FSR=1 FG=1 valhalla/play.sh            plus AMD frame generation
#   valhalla/play.sh shaders               translate the title's shaders ahead (once, about a minute; no game)
# Unattended runs: SECS=<seconds> (time limit), KEYS=<VICTORY_KEYS>, SAVES=<folder> (another save folder),
# LOG=<file>. Any other VICTORY_* variable can be put in front as well.
# Quit by closing the window; the script then stops the wineserver.
#
# Everything lives in VALHALLA_HOME (default: valhalla-xmem-home beside this repository), never in the
# source tree (docs/asset-policy.md): bin/, drivers/, dlls/, prefix/, data/, logs/, game-dir.txt.
# From outside it needs system Wine (tested: 11.23) and the title's folder (your own dump).
# A packaged install (Nix, docs/NIXOS.md) points at its read-only pieces instead of VALHALLA_HOME's:
# VALHALLA_EXE (victory.exe), VALHALLA_MESA_LIB (libvulkan_radeon.so), VALHALLA_VKD3D_DIR, VALHALLA_DLLS.
set -u
REPO="$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd)"
H="${VALHALLA_HOME:-$(dirname "$REPO")/valhalla-xmem-home}"
case "$(readlink -f "$H")/" in "$REPO"/*) echo "VALHALLA_HOME must be outside the source tree"; exit 1;; esac
mkdir -p "$H"
H="$(cd "$H" && pwd)"
# The title's folder: GAME=..., else the first line of $VALHALLA_HOME/game-dir.txt.
[ -z "${GAME:-}" ] && [ -s "$H/game-dir.txt" ] && GAME="$(head -1 "$H/game-dir.txt")"
if [ -z "${GAME:-}" ] || [ ! -f "$GAME/${GAME_EXE:-game.exe}" ]; then
  echo "Title not found: put the path of its folder in $H/game-dir.txt (or GAME=...)"; exit 1
fi
WINE_BIN="${WINE_BIN:-$(command -v wine || echo /usr/bin/wine)}"
WINESERVER_BIN="${WINESERVER_BIN:-$(command -v wineserver || echo /usr/bin/wineserver)}"
for t in "$WINE_BIN" "$WINESERVER_BIN"; do [ -x "$t" ] || { echo "$t is missing: install Wine (tested: 11.23)"; exit 1; }; done
MESA_LIB="${VALHALLA_MESA_LIB:-$H/drivers/mesa/lib/libvulkan_radeon.so}"
VKD3D="${VALHALLA_VKD3D_DIR:-$H/drivers/vkd3d}"
DLLS="${VALHALLA_DLLS:-$H/dlls}"
# victory.exe runs from $H/bin (Microsoft's shader compilers go beside it); a packaged one is copied in.
if [ -n "${VALHALLA_EXE:-}" ] && [ -f "$VALHALLA_EXE" ]; then
  mkdir -p "$H/bin"; cmp -s "$VALHALLA_EXE" "$H/bin/victory.exe" || install -m 644 "$VALHALLA_EXE" "$H/bin/victory.exe"
fi
[ -f "$MESA_LIB" ] && [ -f "$VKD3D/d3d12core.dll" ] && [ -f "$H/bin/victory.exe" ] ||
  { echo "Not built yet: valhalla/build.sh drivers, then valhalla/build.sh"; exit 1; }
win() { printf 'Z:%s' "${1//\//\\}"; }
if pgrep -f '[v]ictory\.exe run' >/dev/null; then echo "The game is running already."; exit 1; fi

# Wine and the graphics driver. The patched RADV is used by this game only (VK_DRIVER_FILES).
export WINESERVER="$WINESERVER_BIN"
export WINEPREFIX="${PREFIX:-$H/prefix}" WINEDEBUG="${WINEDEBUG:--all}" WINEFSYNC=1 GLIBC_TUNABLES=glibc.pthread.rseq=0
export WINEDLLOVERRIDES='mmdevapi=b;d3d12,d3d12core,dxgi=n;d3dcompiler_47,dxil=n,b;winemenubuilder.exe=d'
mkdir -p "$H/data/cache" "$H/data/saves" "$H/data/mesa-cache" "$H/data/vkd3d-cache" "$H/logs"
# The driver description with the path this folder is at now (the folder may move).
printf '{\n    "ICD": {\n        "api_version": "1.4.363",\n        "library_arch": "64",\n        "library_path": "%s"\n    },\n    "file_format_version": "1.0.1"\n}\n' \
  "$MESA_LIB" > "$H/data/radeon_icd.json"
export VK_DRIVER_FILES="$H/data/radeon_icd.json"
export MESA_SHADER_CACHE_DIR="$H/data/mesa-cache" VKD3D_SHADER_CACHE_PATH="$H/data/vkd3d-cache"
# Mesa keeps 1 GB of compiled shaders by default; the title's pipelines can outgrow that, and evicted
# ones are compiled again (long starts, hitches). The cache is this game's alone.
export MESA_SHADER_CACHE_MAX_SIZE="${MESA_SHADER_CACHE_MAX_SIZE:-10G}"
export RADV_PERFTEST="${RADV_PERFTEST-nosam}" DISABLE_LSFGVK=1

# A new prefix the first time; pads through SDL (DualSense/DualShock read as a mapped pad, not raw HID).
if [ ! -f "$WINEPREFIX/system.reg" ]; then
  echo "Making a Wine prefix (once, about a minute) ..."
  WINEDLLOVERRIDES='mscoree,mshtml=d;winemenubuilder.exe=d' "$WINE_BIN" wineboot -u >/dev/null 2>&1
  "$WINE_BIN" reg add 'HKLM\System\CurrentControlSet\Services\winebus' /v DisableHidraw /t REG_DWORD /d 1 /f >/dev/null 2>&1
  "$WINESERVER_BIN" -w
  [ -f "$WINEPREFIX/system.reg" ] || { echo "Wine could not make the prefix in $WINEPREFIX (try: $WINE_BIN wineboot -u)"; exit 1; }
fi
# vkd3d-proton and DXVK's dxgi in the prefix, Microsoft's shader compiler beside the program.
# (install, not cp: the sources may be read-only, and a read-only copy could not be replaced later.)
S="$WINEPREFIX/drive_c/windows/system32"
for f in d3d12.dll d3d12core.dll; do cmp -s "$VKD3D/$f" "$S/$f" || install -m 644 "$VKD3D/$f" "$S/$f"; done
for f in dxgi.dll d3dcompiler_47.dll dxil.dll; do
  [ -f "$DLLS/$f" ] || { echo "$DLLS/$f is missing (README: Third-party DLLs)"; exit 1; }
done
cmp -s "$DLLS/dxgi.dll" "$S/dxgi.dll" || install -m 644 "$DLLS/dxgi.dll" "$S/dxgi.dll"
for f in d3dcompiler_47.dll dxil.dll; do cmp -s "$DLLS/$f" "$H/bin/$f" || install -m 644 "$DLLS/$f" "$H/bin/$f"; done

# The runtime: paths, picture, input.
export VICTORY_GAME_DIR="$(win "$GAME")" VICTORY_CACHE_DIR="$(win "$H/data/cache")"
export VICTORY_DATA_DIR="$(win "${SAVES:-$H/data/saves}")" VICTORY_DXIL="$(win "$DLLS/dxil.dll")"
export VICTORY_OUTPUT="${XOUT:-${VICTORY_OUTPUT:-1920x1080}}" VICTORY_FRAME_INTERVAL_MS="${VICTORY_FRAME_INTERVAL_MS:-16.667}"
export VICTORY_BVH_BUILDER="${VICTORY_BVH_BUILDER:-0}"   # 1: ray tracing (about three times slower)
# Mouse and keyboard as on a PC: a click into the window captures the mouse, Esc/P frees it.
export VICTORY_KBM_PC="${VICTORY_KBM_PC:-1}"
# xmem's own mouse path (raw WM_INPUT) is on by default in the code and turns the mouse look above off;
# under Wine/Wayland its motion did not turn the camera. =1 for it.
export VICTORY_NATIVE_INPUT="${VICTORY_NATIVE_INPUT:-0}"
# One pad for the title, fed by a controller, the keyboard and the mouse; otherwise a connected
# controller silences the mouse.
export VICTORY_ONE_PAD="${VICTORY_ONE_PAD:-1}"
if [ "${FSR:-0}" = 1 ]; then
  # FSR 4 needs AMD's driver part (amdxcffx64.dll) and Proton's bridge to it (amdxc64.dll, a Wine builtin
  # DLL: no "=n" override, or Wine refuses it). vkd3d-proton loads amdxc64.dll when it makes the device;
  # without it FidelityFX offers FSR 3.1 only and the title's own FSR runs, which leaves the world black.
  [ -f "$DLLS/fsr4/amdxc64.dll" ] && [ -f "$DLLS/fsr4/amdxcffx64.dll" ] && [ -f "$DLLS/fidelityfx/amd_fidelityfx_upscaler_dx12.dll" ] ||
    { echo "FSR needs $DLLS/fsr4/ and $DLLS/fidelityfx/ (README: Third-party DLLs); start without FSR=1"; exit 1; }
  for f in amdxc64.dll amdxcffx64.dll; do cmp -s "$DLLS/fsr4/$f" "$S/$f" || install -m 644 "$DLLS/fsr4/$f" "$S/$f"; done
  [ "${FG:-0}" = 1 ] && export VICTORY_FIDELITYFX_FRAMEGEN=1
  export VICTORY_FIDELITYFX_DIR="$(win "$DLLS/fidelityfx")" FSR4_UPGRADE=1 VICTORY_UPSCALER=7 VICTORY_FFX_SCALE="${VICTORY_FFX_SCALE:-0.6667}"
fi
[ "${FG:-0}" = 1 ] && [ "${FSR:-0}" != 1 ] && { echo "Frame generation needs FSR=1"; exit 1; }
[ -n "${KEYS:-}" ] && export VICTORY_KEYS="$KEYS"

if [ "${1:-}" = shaders ]; then
  cd "$H/bin"
  "$WINE_BIN" "$H/bin/victory.exe" shaders "$(win "$GAME/${SHADERS:-shaders.rpf}")" 2>&1 | sed -u 's/\x1b\[[0-9;]*m//g'
  rc=${PIPESTATUS[0]}; "$WINESERVER_BIN" -k 2>/dev/null; exit $rc
fi
EXE="${EXE:-$H/bin/victory.exe}"
run=("$WINE_BIN" "$EXE" run "$(win "$GAME/${GAME_EXE:-game.exe}")" --execute --console "${CONSOLE:-series-x}")
[ -n "${SECS:-}" ] && run=(timeout "$SECS" "${run[@]}")
# Feral GameMode (performance CPU governor and scheduling while the game runs), when it is installed;
# GAMEMODE=0 to start without it.
gamemode=no
if [ "${GAMEMODE:-1}" != 0 ] && command -v gamemoderun >/dev/null; then run=(gamemoderun "${run[@]}"); gamemode=yes; fi
# Wine waits on the kernel's NT sync driver when it can open /dev/ntsync (Linux 6.14+), else on the
# wineserver: the driver is much cheaper for a title with many threads.
if [ -r /dev/ntsync ] && [ -w /dev/ntsync ]; then ntsync=yes; else ntsync="no (load the ntsync module; docs/NIXOS.md)"; fi
LOG="${LOG:-$H/logs/play.log}"
printf 'play.sh: ntsync %s, gamemode %s, %s\n' "$ntsync" "$gamemode" "$("$WINE_BIN" --version 2>/dev/null)" | tee "$LOG"
# Nothing of the game is left running, however play.sh ends (closed window, Ctrl+C, the launcher's Stop,
# a closed terminal).
cleanup() {
  trap - EXIT INT TERM HUP
  sleep 2; pkill -f '[v]ictory\.exe run' 2>/dev/null; "$WINESERVER_BIN" -k 2>/dev/null; sleep 2; pkill -9 -f '[v]ictory\.exe run' 2>/dev/null
}
trap cleanup EXIT
trap 'echo "exit 130 (interrupted)" >> "$LOG"; exit 130' INT
trap 'echo "exit 143 (terminated)" >> "$LOG"; exit 143' TERM
trap 'echo "exit 129 (hang-up)" >> "$LOG"; exit 129' HUP
cd "$H/bin"
# In the background and waited for: bash runs a trap only after a foreground command ends, so a signal
# to play.sh alone (not to the game too) would wait for the game; `wait` returns at once.
rcfile="$H/logs/.play-rc"; rm -f "$rcfile"
{ "${run[@]}" 2>&1; echo $? > "$rcfile"; } | sed -u 's/\x1b\[[0-9;]*m//g' >> "$LOG" &
wait $!
rc=$(cat "$rcfile" 2>/dev/null || echo 1)
cleanup
echo "exit $rc" >> "$LOG"
exit $rc
