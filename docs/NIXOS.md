# Valhalla-xmem on NixOS

This guide is for **NixOS unstable** (nixos-unstable, or nixpkgs-unstable on top of a stable release).
The repository is a flake: it builds every piece from source or from pinned downloads, applies the
patches in `patches/`, and installs two commands:

| Command | What it does |
|---|---|
| `valhalla-xmem` | the launcher (presets, FSR, frame generation, Play/Stop, system check) |
| `valhalla-xmem-play` | `valhalla/play.sh` without the launcher (`valhalla-xmem-play shaders` translates the shaders) |

**You still need your own dump of a title you own.** Nothing from any game is in this repository or in
the Nix package.

## What the flake builds

| Piece | Version | Patched | Nix attribute |
|---|---|---|---|
| RADV (Mesa's AMD Vulkan driver), RADV only | Mesa 26.3.1 | `patches/mesa.patch` (unified memory) | `mesa-radv-xmem` |
| vkd3d-proton, cross-built with MinGW | commit `71cae091` | `patches/vkd3d.patch` | `vkd3d-proton-xmem` |
| `victory.exe` (Rust, `x86_64-pc-windows-msvc`) | this tree, Rust from `rust-toolchain.toml` | – | `victory` |
| Wine, WoW64, plain (not staging) | 11.23 (nixpkgs' own once it reaches 11.23) | – | `wine` |
| Third-party DLLs (pinned hashes) | see below | – | `dlls` |
| Launcher + play script, wrapped | this tree | paths only | `default` |

The patched RADV is used by the game alone, through `VK_DRIVER_FILES`. Your system's Mesa
(`hardware.graphics`) is not replaced or changed.

`patches/wine.patch` (a patched wineserver) is **not** used: it belongs to xmem's older `setup.sh`
path, does not apply to Wine 11.x, and `valhalla/play.sh` (which the package runs) never used it.

The DLLs in the `dlls` package, laid out as `VALHALLA_HOME/dlls/` expects them:

| File | From |
|---|---|
| `dxgi.dll` | DXVK 3.1.1 release, `x64/` |
| `d3dcompiler_47.dll` | Microsoft's, the copy xmem's `setup.sh` fetches (mozilla/fxc2) |
| `dxil.dll`, `dxcompiler.dll` | Microsoft DirectXShaderCompiler v1.9.2609 release |
| `fidelityfx/amd_fidelityfx_upscaler_dx12.dll`, `fidelityfx/amd_fidelityfx_framegeneration_dx12.dll` | AMD FidelityFX SDK v2.4.0 |
| `fsr4/amdxcffx64.dll` | AMD's FSR 4 driver part (the file `setup.sh` fetches) |
| `fsr4/amdxc64.dll` | Proton's bridge, copied out of nixpkgs' `proton-ge-bin` (GE-Proton) |

## Licences you accept

Building `victory.exe` needs Microsoft's C runtime and Windows SDK (nixpkgs' `windows.sdk`, fetched
with xwin), and the runtime needs Microsoft's and AMD's DLLs above. They are not free software.
**The flake's own packages accept the Microsoft Software License Terms
(<https://visualstudio.microsoft.com/license-terms/mt644918/>) and allow these unfree packages for you**,
as cargo-xwin and `setup.sh` do on other distributions. Read the terms before you build. If you would
rather accept them in your own configuration, use the overlay (section 3c) instead.

## 1. Check the hardware

- **An AMD graphics card** (RDNA 3 or 4 recommended). NVIDIA and Intel cards do not work: the memory
  mapping is a RADV patch.
- **Resizable BAR** ("Smart Access Memory", "Above 4G Decoding") switched on in the firmware. Check:

  ```sh
  nix shell nixpkgs#vulkan-tools -c vulkaninfo | grep -B1 -A3 'memoryHeaps\[0\]'
  ```

  The `DEVICE_LOCAL` heap should be about as large as your VRAM, and there should be a memory type that
  is `DEVICE_LOCAL | HOST_VISIBLE`. Without it the runtime stops at start ("unified memory is not there").
- **32 GB of RAM** or more, and about 40 GB of free disk space for the first build (Nix store and
  temporary build directories; `nix-collect-garbage` gives most of it back afterwards).
- **x86_64** only.

## 2. Make sure flakes are on

Flakes must be enabled (they are, if your system is already a flake):

```nix
nix.settings.experimental-features = [ "nix-command" "flakes" ];
```

## 3. Add it to your system flake

### 3a. With the NixOS module (recommended)

In your system's `flake.nix`:

```nix
{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    valhalla-xmem = {
      url = "github:m0rkiss/valhalla-xmem";
      # Optional: build against your nixpkgs (fewer duplicate libraries). The pieces that matter are pinned
      # inside this flake either way (Mesa, vkd3d-proton, Rust, Wine 11.23, the DLLs).
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { nixpkgs, valhalla-xmem, ... }: {
    nixosConfigurations.my-pc = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        ./configuration.nix
        valhalla-xmem.nixosModules.default
        { programs.valhalla-xmem.enable = true; }
      ];
    };
  };
}
```

Then:

```sh
sudo nixos-rebuild switch --flake .#my-pc
```

The module installs the package and sets, with `mkDefault` (your own settings win):

- `hardware.graphics.enable = true` (the Vulkan loader the game's Wine uses);
- `hardware.steam-hardware.enable = true` (udev rules so DualSense/DualShock and other pads are usable);
- `programs.valhalla-xmem.ntsync` (on with Linux 6.14+, the default kernel is newer): loads the `ntsync`
  kernel module and lets users open `/dev/ntsync`, see "Performance" below;
- `programs.valhalla-xmem.gamemode` (on): `programs.gamemode.enable`, see "Performance" below.

Both can be switched off: `programs.valhalla-xmem.ntsync = false;`, `programs.valhalla-xmem.gamemode = false;`.

### 3b. Only the package

Without the module, add the package yourself (system-wide or in Home Manager), and make sure
`hardware.graphics.enable = true;` is set:

```nix
environment.systemPackages = [ valhalla-xmem.packages.x86_64-linux.default ];
# or, in Home Manager:
home.packages = [ inputs.valhalla-xmem.packages.x86_64-linux.default ];
```

### 3c. Through the overlay (your nixpkgs, your licence settings)

```nix
nixpkgs.overlays = [ valhalla-xmem.overlays.default ];
nixpkgs.config.microsoftVisualStudioLicenseAccepted = true;
nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) [
  "win-sdk" "xwin-fetch-msvc" "valhalla-xmem-dlls"
];
environment.systemPackages = [ pkgs.valhalla-xmem ];
# with the module: programs.valhalla-xmem.package = pkgs.valhalla-xmem;
```

### Variants

`valhalla-xmem.lib.mkValhalla` builds the set with other options:

```nix
programs.valhalla-xmem.package = (valhalla-xmem.lib.mkValhalla {
  inherit pkgs;            # with the overlay's licence settings (3c)
  profile = "release";     # "diag" (default: frame generation, diagnostics) or "release" (no frame generation)
  cpuTarget = null;        # plain x86-64 instead of x86-64-v3 (AVX2); the titles need AVX2 anyway
  optimizeDiag = false;    # the diag build as upstream compiles it (no LTO): builds faster
  fsr4Bridge = false;      # do not download GE-Proton for amdxc64.dll (FSR 4 then needs your own dlls/, section 6)
  # wine = pkgs.wineWow64Packages.unstable;  # another Wine; it must be 11.23 or newer
}).valhalla-xmem;
```

`packages.x86_64-linux.valhalla-xmem-release` is the release profile, ready made.

### Try it without installing

```sh
nix run github:m0rkiss/valhalla-xmem              # the launcher
nix run github:m0rkiss/valhalla-xmem#play         # play.sh
nix build github:m0rkiss/valhalla-xmem            # only build (./result/bin/)
```

## 4. The first build

Nothing of this is in the public binary cache except the dependencies, so the first build compiles on
your machine:

| Piece | About |
|---|---|
| Wine 11.23 (until nixpkgs has it) | 20–40 minutes |
| RADV | 3–5 minutes |
| vkd3d-proton | 2–4 minutes |
| `victory.exe` | 2–5 minutes |
| GE-Proton download (for `amdxc64.dll`) | ~0.5 GB, once |
| Microsoft SDK download (xwin) | ~1 GB, once |

Later rebuilds only redo what changed.

## 5. Point it at your dump and play

Everything the game writes goes to `VALHALLA_HOME`, by default
`${XDG_DATA_HOME:-~/.local/share}/valhalla-xmem`: the Wine prefix, the caches, the saves, the logs and
`game-dir.txt`. Set `VALHALLA_HOME` to put it elsewhere (not inside a source checkout).

```sh
mkdir -p ~/.local/share/valhalla-xmem
echo /path/to/your/dump > ~/.local/share/valhalla-xmem/game-dir.txt   # the folder with game.exe
valhalla-xmem                                                       # the launcher
```

The launcher can also pick the folder (System, The game). On the first Play it translates the shaders
(about a minute) and then builds every pipeline: **the first start takes about 5–7 minutes**; later
starts take under a minute. The launcher is also in your desktop's menu as "Valhalla-xmem".

Without the launcher:

```sh
valhalla-xmem-play shaders                       # once: translate the shaders
valhalla-xmem-play                               # 1920x1080, no upscaler
XOUT=2560x1440 FSR=1 valhalla-xmem-play          # 1440p with FSR 4 Quality
XOUT=2560x1440 FSR=1 FG=1 valhalla-xmem-play     # plus frame generation
GAME=/path/to/dump valhalla-xmem-play            # another dump, without game-dir.txt
```

All the variables of the README's "Settings" table work the same way. The log of the last run is
`~/.local/share/valhalla-xmem/logs/play.log`.

**Controls:** controllers work through SDL (DualSense/DualShock, Xbox pads). Mouse and keyboard work as on
a PC: click into the window to capture the mouse, Esc or P frees it. F3 shows or hides the stats panel.

## Performance

The runtime is limited by the CPU more than by the graphics card (FSR 4 barely changes the frame time),
so what helps is on the CPU side. The package and the module do these by default:

| What | Effect | How to check or switch off |
|---|---|---|
| `ntsync` kernel driver | Wine waits on the kernel's NT sync driver instead of a round trip to the wineserver for every wait: cheaper for a title with many threads | the first line of `logs/play.log` says `ntsync yes`; module: `programs.valhalla-xmem.ntsync = false` |
| GameMode | the CPU governor goes to performance while the game runs | `logs/play.log`: `gamemode yes`; one run without: `GAMEMODE=0` |
| `victory.exe` with release code generation | the diag build (needed for frame generation) is compiled with thin LTO and one code unit, as the release profile, and for x86-64-v3 (AVX2, as xmem's own build.sh) | `optimizeDiag = false`, `cpuTarget = null` (section 3, Variants) |
| a 10 GB Mesa shader cache for the game | pipelines are not evicted and compiled again (Mesa's default is 1 GB) | `MESA_SHADER_CACHE_MAX_SIZE=...` |
| the launcher pauses its animated background while the game runs | it repainted the whole window about 60 times a second, also behind the game | – |

None of these was measured on a running title here (no AMD card in the build machine): compare with the
stats panel (F3) before and after if you want numbers.

Without the module, the same by hand:

```nix
boot.kernelModules = [ "ntsync" ];                                  # Linux 6.14 or newer
services.udev.extraRules = ''KERNEL=="ntsync", MODE="0666"'';
programs.gamemode.enable = true;
```

Also worth knowing: keep other heavy programs (browsers above all) closed while you play: 32 GB is the
minimum.

## 6. Using your own DLLs

The packaged DLLs are used unless **`VALHALLA_HOME/dlls/` exists**: then that folder is used instead, in
full, with the layout of the README's "Third-party DLLs" table. To change only one file (for example
`amdxc64.dll` from your Steam Proton), start from a copy of the packaged set:

```sh
D=~/.local/share/valhalla-xmem/dlls
cp -rL --no-preserve=mode "$(nix build --no-link --print-out-paths github:m0rkiss/valhalla-xmem#dlls)" "$D"
cp ~/.steam/steam/steamapps/common/Proton\ -\ Experimental/files/lib/wine/x86_64-windows/amdxc64.dll "$D/fsr4/"
```

`VALHALLA_DLLS=/some/folder` picks a folder for one run.

The wrapper's other settings can be overridden the same way, for one run or in your shell:
`WINE_BIN`/`WINESERVER_BIN` (another Wine), `VALHALLA_EXE` (another `victory.exe`),
`VALHALLA_MESA_LIB` (another `libvulkan_radeon.so`), `VALHALLA_VKD3D_DIR` (another vkd3d-proton).

## 7. Developing on NixOS

`nix develop` in the checkout gives a shell with everything `valhalla/build.sh`, `valhalla/play.sh`,
the launcher and cargo need: the Rust toolchain from `rust-toolchain.toml` (with the Windows target),
cargo-xwin, clang-cl/lld/llvm, MinGW-w64, meson/ninja/python-mako/glslang and Mesa's libraries, Wine 11.23
(`WINE_BIN`/`WINESERVER_BIN` are set, as there is no `/usr/bin/wine` on NixOS) and PySide6.

```sh
nix develop
valhalla/build.sh drivers           # patched RADV + vkd3d-proton into ../valhalla-xmem-home
valhalla/build.sh                   # victory.exe
python3 valhalla/launcher/valhalla.py
```

This is the workflow of [INSTALL.md](../INSTALL.md), unchanged; the DLLs then come from
`../valhalla-xmem-home/dlls/` (copy them from `nix build .#dlls` as in section 6). With direnv:
`echo "use flake" > .envrc && direnv allow`.

To build the packaged pieces from a checkout: `nix build .#victory`, `.#mesa-radv-xmem`,
`.#vkd3d-proton-xmem`, `.#wine`, `.#dlls`, or `.#default` for everything.

## Troubleshooting

| Symptom | Cause, fix |
|---|---|
| "unified memory is not there" at start | resizable BAR is off, or the card is not AMD (section 1) |
| `Microsoft Software License Terms are not accepted` | you use the overlay: set `nixpkgs.config.microsoftVisualStudioLicenseAccepted = true` (3c) |
| `... has an unfree license ... refusing to evaluate` | overlay: allow `win-sdk`, `xwin-fetch-msvc`, `valhalla-xmem-dlls` (3c) |
| `Title not found` | write the dump's folder into `~/.local/share/valhalla-xmem/game-dir.txt`, or set `GAME=` |
| black world, only the HUD | FSR without its DLLs: with your own `dlls/` folder, check `fidelityfx/` and `fsr4/`; or play without FSR |
| FSR 3.1 instead of 4 in the log | `fsr4/amdxc64.dll` is missing (`fsr4Bridge = false` without your own copy), or `WINEDLLOVERRIDES` forces `amdxc64` to "native" |
| no controller | the module sets `hardware.steam-hardware.enable`; without the module, set it yourself; log out and in once |
| the launcher does not open (Qt platform plugin error) | start it from the package (`valhalla-xmem`), not with a plain `python3 valhalla.py` outside `nix develop` |
| a very long first start | the pipelines are built once; later starts are quick |
| `ntsync no` in the log | the module is off or the kernel older than 6.14; `ls -l /dev/ntsync` should show `crw-rw-rw-` |
| game processes left after closing a terminal | should not happen any more (play.sh cleans up on Ctrl+C, Stop and a closed terminal); `wineserver -k` with `WINEPREFIX=~/.local/share/valhalla-xmem/prefix` ends them |
| crash in the first minutes | the title's own code; start again |
| hash mismatch for a download | an upstream file changed; please report it (every download is pinned) |

To start over with a fresh Wine prefix, delete `~/.local/share/valhalla-xmem/prefix/` (saves are in
`data/saves/` and are kept).

## Updating

```sh
nix flake update valhalla-xmem          # in your system flake
sudo nixos-rebuild switch --flake .#my-pc
```

To remove it: drop the input and the module, rebuild, and delete `~/.local/share/valhalla-xmem/`.
