#!/bin/sh
# patch-dawn-d3d12-hdr.sh [DAWN_SRC]: give Dawn's Windows swapchain a colour
# space. Windows presents HDR through DXGI colour spaces: a 16-bit float
# swapchain is scRGB (linear, SDR white 1.0), a 10-bit one is HDR10 (PQ,
# BT.2020). Dawn creates the swapchain but never says which, so a float
# swapchain would stay in the default sRGB space and the HDR surface would be
# misinterpreted. The same patch is what makes the recomp's HDR setting work on
# Windows, the way CAMetalLayer's extended range does on the Mac.
#
# Idempotent: running it twice changes nothing.
set -eu

SRC=${1:-$(cd "$(dirname "$0")/../../build-win-cross/game/_deps/dawn-src" && pwd 2>/dev/null || true)}
[ -n "${SRC:-}" ] && [ -f "$SRC/src/dawn/native/d3d/SwapChainD3D.cpp" ] ||
    { echo "patch-dawn-d3d12-hdr.sh: no $SRC/src/dawn/native/d3d/SwapChainD3D.cpp" >&2; exit 1; }

FILE=$SRC/src/dawn/native/d3d/SwapChainD3D.cpp
if grep -q "GXRuntime recomp patch: DXGI colour space" "$FILE"; then
    echo "already patched: $FILE"
    exit 0
fi

python3 - "$FILE" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
text = path.read_text()

old = """    DAWN_TRY(CheckHRESULT(swapChain1.As(&mDXGISwapChain), "Gettting IDXGISwapChain1"));

    return CollectSwapChainBuffers();
}"""
new = """    // GXRuntime recomp patch: DXGI colour space for HDR. A 16-bit float
    // swapchain is scRGB (linear, SDR white 1.0); a 10-bit one is HDR10 (PQ,
    // BT.2020). Without this the surface is presented as if it held sRGB and
    // the recomp's HDR picture is misinterpreted.
    ComPtr<IDXGISwapChain3> swapChain3;
    if (SUCCEEDED(swapChain1.As(&swapChain3))) {
        DXGI_COLOR_SPACE_TYPE colourSpace = DXGI_COLOR_SPACE_RGB_FULL_G22_NONE_P709;
        switch (mConfig.format) {
            case DXGI_FORMAT_R16G16B16A16_FLOAT:
                colourSpace = DXGI_COLOR_SPACE_RGB_FULL_G10_NONE_P709;
                break;
            case DXGI_FORMAT_R10G10B10A2_UNORM:
                colourSpace = DXGI_COLOR_SPACE_RGB_FULL_G2084_NONE_P2020;
                break;
            default:
                break;
        }
        if (colourSpace != DXGI_COLOR_SPACE_RGB_FULL_G22_NONE_P709) {
            UINT support = 0;
            if (SUCCEEDED(swapChain3->CheckColorSpaceSupport(colourSpace, &support)) &&
                (support & DXGI_SWAP_CHAIN_COLOR_SPACE_SUPPORT_FLAG_PRESENT) != 0) {
                (void)swapChain3->SetColorSpace1(colourSpace);
            }
        }
    }

    DAWN_TRY(CheckHRESULT(swapChain1.As(&mDXGISwapChain), "Gettting IDXGISwapChain1"));

    return CollectSwapChainBuffers();
}"""
assert old in text, "swapchain tail not found"
path.write_text(text.replace(old, new, 1))
print("patched:", path)
PY
