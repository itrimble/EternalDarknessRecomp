Eternal Darkness Recomp - Windows (64-bit)
==========================================

Eternal Darkness: Sanity's Requiem as a native Windows game. You need your own
image of the European GameCube disc (GEDP01), as an .iso or .gcm. The USA disc
is not supported.

1. Unzip this folder somewhere you can write to, such as Documents or a Games
   folder (not Program Files).
2. Put your disc image in the "dump" folder. Any file name works.
3. Double-click play.bat. If Windows says it protected your PC, click
   "More info", then "Run anyway". A black window stays open behind the game
   while it runs; that's normal.

The game's program comes ready-made in this folder; its graphics, sound and
music come from your disc. The first start takes a second or two longer while
it reads what it needs from the disc.

HD textures (recommended)
-------------------------
Download both, unpack them (7-Zip opens the .7z file), and put the two folders
in the "textures" folder in this folder.

- Eternal Darkness HD Texture Pack by Zombie (DDS, 2.9 GB .7z, on Mega):
  https://mega.nz/file/6m5TQToI#v09Y_gYdtZ24WTT6BlfCeM5uvw1nRs3QozcYZkUVVqg
- PAL supplement, the European disc's screens, words and Tome inventory page
  the pack misses (DDS, 13.2 MB .zip):
  https://www.bouncingball.mobi/eternaldarkness/files/ED-PAL-supplement-dds.zip?v=3

Leave both folders as they are; the supplement wins where they overlap.
Options > Graphics > HD textures turns them on and off.

Saves, settings and logs stay in this folder (saves\, settings.ini,
ed-*.dolcard, logs\). To update, copy a new build over this folder: your
saves, settings, disc and textures stay. If something goes wrong, send the
files in saves\reports\ and logs\play.log with a few words on what you were
doing.

Source and licences: https://github.com/griches/EternalDarknessRecomp
(licenses\ holds every component's licence text).

Building it on the Mac (MSVC ABI, no Windows machine)
-----------------------------------------------------
The xwin route produces a Windows binary from this Mac:

  brew install llvm ninja cmake
  xwin --accept-license splat --output /opt/xwin
  export XWIN_DIR=/opt/xwin
  tools/win/build-win-cross.sh

That builds the game with Dawn from source: its Direct3D 12 backend needs the
Windows SDK headers, which is what xwin provides (mingw's headers stop at
DXProgrammableCapture.h). SDL is Aurora's pinned prebuilt package, so the game
links SDL3.dll 3.4.10, as the release does.

Then gather the folder and zip it, still on the Mac:

  tools/win/stage-win-cross.sh
  tools/win/make-win-package.sh build-win-cross/win-stage

The stage adds Microsoft's dxcompiler.dll, dxil.dll and d3dcompiler_47.dll.
Dawn compiles the Direct3D 12 shaders with the first two at runtime and opens
the third when it sets the backend up. Windows does not carry any of them where
Dawn looks: d3dcompiler_47.dll lives in System32, while Dawn searches beside the
executable, so all three ship. The first two come from a pinned
DirectXShaderCompiler release; put Microsoft's x64 d3dcompiler_47.dll in
build-win-cross/d3dcompiler/ (Windows SDK Redist\D3D\x64, or the system32 copy
after `winetricks d3dcompiler_47`), and the stage writes its SHA-256 to
win-stage/build-d3dcompiler-sha.

Dawn needs two source patches on Windows, both in tools/win and both safe to
run twice: patch-dawn-d3d11on12.sh makes the D3D11On12 export optional (Wine and
D3DMetal do not provide it) and patch-dawn-d3d12-hdr.sh gives the swapchain its
DXGI colour space, scRGB for a 16-bit float one and HDR10 PQ for a 10-bit one,
which is what makes the HDR setting work on Windows.

The executable is a GUI-subsystem program, so no console window opens beside
the game. Its diagnostics go to saves/log.txt (stdout and stderr both), and
ED_LOG_STDERR=1 keeps them on stderr for a terminal or a debugger.

On the Mac, Wine alone is not enough: it opens a window, Dawn finds no Direct3D
12 adapter, falls back to the null backend and aborts on its first staging
buffer. CrossOver 25.1 with Apple's D3DMetal does run it. Set
CX_GRAPHICS_BACKEND=d3dmetal in the bottle, put its GPTK d3d12.dll and dxgi.dll
ahead on WINEDLLPATH, and build Dawn with tools/win/patch-dawn-d3d11on12.sh
applied; the game then draws at 38 to 60 a second. The executable needs no
change for that.
