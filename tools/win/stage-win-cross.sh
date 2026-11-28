#!/bin/sh
# stage-win-cross.sh [BUILD] [STAGE]: gather what the Windows package needs from
# the cross build made on this Mac by tools/win/build-win-cross.sh, in the
# layout tools/win/make-win-package.sh takes (bin/, lic/, sdl-licenses/,
# build-commit). Unlike tools/win/stage-win-build.bat this runs no Windows
# machine: the build tree already holds the exe, the SDL3.dll Aurora pinned and
# the Dawn DLL.
#
# D3D12 shaders are compiled at runtime by Microsoft's dxcompiler.dll and
# dxil.dll, which Windows does not carry; they come from a pinned
# DirectXShaderCompiler release and are fetched here when missing. Set DXC_DIR
# to a bin/x64 folder of your own instead.
#
# Dawn also opens d3dcompiler_47.dll when it sets the D3D12 backend up. On a
# good Windows install that file is in System32, but Dawn searches beside the
# executable, so the package carries Microsoft's x64 copy as well. Put it in
# $BUILD/d3dcompiler/ (or point D3DCOMPILER_DIR at the folder): the Windows SDK
# Redist\D3D\x64 copy, or the one `winetricks d3dcompiler_47` leaves in a
# prefix's system32.
#
#   tools/win/stage-win-cross.sh
#   tools/win/make-win-package.sh build-win-cross/win-stage
set -eu

SRC=$(cd "$(dirname "$0")/../.." && pwd)
BUILD=$(cd "${1:-$SRC/build-win-cross}" && pwd)
STAGE=${2:-$BUILD/win-stage}
GAME=$BUILD/game
DXC_DIR=${DXC_DIR:-$BUILD/dxc/bin/x64}
DXC_VERSION=v1.9.2609
DXC_ZIP=dxc_2026_09_29.zip
DXC_URL="https://github.com/microsoft/DirectXShaderCompiler/releases/download/$DXC_VERSION/$DXC_ZIP"
DXC_SHA=ad31b1fc8443175d204f77a611fdb3ef2ec42759bdc2f1167368de24a4a7e7f1
D3DCOMPILER_DIR=${D3DCOMPILER_DIR:-$BUILD/d3dcompiler}

[ -f "$GAME/EternalDarkness.exe" ] ||
    { echo "stage-win-cross.sh: no $GAME/EternalDarkness.exe; run tools/win/build-win-cross.sh" >&2; exit 1; }

if [ ! -f "$DXC_DIR/dxcompiler.dll" ]; then
    command -v curl >/dev/null || { echo "curl is needed to fetch the shader compiler" >&2; exit 1; }
    command -v unzip >/dev/null || { echo "unzip is needed to unpack the shader compiler" >&2; exit 1; }
    if [ ! -f "$BUILD/$DXC_ZIP" ]; then
        echo "fetching $DXC_URL"
        curl -fsSL -o "$BUILD/$DXC_ZIP" "$DXC_URL"
    fi
    got=$(shasum -a 256 "$BUILD/$DXC_ZIP" | cut -d' ' -f1)
    [ "$got" = "$DXC_SHA" ] ||
        { echo "stage-win-cross.sh: $DXC_ZIP is $got, not $DXC_SHA" >&2; exit 1; }
    rm -rf "$BUILD/dxc"
    # unzip exits 1 over the archive's backslash path separators even though it
    # unpacks everything; the check below is what decides.
    unzip -q "$BUILD/$DXC_ZIP" -d "$BUILD/dxc" || true
fi
[ -f "$DXC_DIR/dxil.dll" ] ||
    { echo "stage-win-cross.sh: no $DXC_DIR/dxil.dll" >&2; exit 1; }
[ -f "$D3DCOMPILER_DIR/d3dcompiler_47.dll" ] || {
    echo "stage-win-cross.sh: no $D3DCOMPILER_DIR/d3dcompiler_47.dll" >&2
    echo "  copy Microsoft's x64 d3dcompiler_47.dll there (Windows SDK" >&2
    echo "  Redist/D3D/x64, or winetricks d3dcompiler_47 and take the prefix's" >&2
    echo "  system32 copy) or set D3DCOMPILER_DIR" >&2
    exit 1
}
D3DCOMPILER_SHA=$(shasum -a 256 "$D3DCOMPILER_DIR/d3dcompiler_47.dll" | cut -d' ' -f1)

rm -rf "$STAGE"
mkdir -p "$STAGE/bin" "$STAGE/lic" "$STAGE/sdl-licenses/SDL3"
cp "$GAME/EternalDarkness.exe" "$STAGE/bin/"
cp "$GAME/_deps/dawn-build/webgpu_dawn.dll" "$STAGE/bin/"
cp "$GAME/_deps/sdl3_prebuilt-src/lib/x64/SDL3.dll" "$STAGE/bin/"
cp "$DXC_DIR/dxcompiler.dll" "$DXC_DIR/dxil.dll" "$STAGE/bin/"
cp "$D3DCOMPILER_DIR/d3dcompiler_47.dll" "$STAGE/bin/"
printf '%s\n' "$D3DCOMPILER_SHA" > "$STAGE/build-d3dcompiler-sha"

# Each fetched library's licence text, as make-win-package.sh expects: one
# folder per _deps entry, and FreeType's FTL beside its LICENSE.TXT.
for dep in "$GAME"/_deps/*-src; do
    [ -d "$dep" ] || continue
    name=$(basename "$dep")
    for l in LICENSE LICENSE.txt LICENSE.TXT LICENSE.md COPYING; do
        if [ -f "$dep/$l" ]; then
            mkdir -p "$STAGE/lic/$name"
            cp "$dep/$l" "$STAGE/lic/$name/"
            break
        fi
    done
done
[ -f "$GAME/_deps/freetype-src/docs/FTL.TXT" ] &&
    cp "$GAME/_deps/freetype-src/docs/FTL.TXT" "$STAGE/lic/freetype-src/"
cp "$GAME/_deps/sdl3_prebuilt-src/LICENSE.txt" "$STAGE/sdl-licenses/SDL3/LICENSE.txt"
git -C "$SRC" rev-parse HEAD > "$STAGE/build-commit"

echo "stage: $STAGE"
echo "next:  $SRC/tools/win/make-win-package.sh \"$STAGE\""
