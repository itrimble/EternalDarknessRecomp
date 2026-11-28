#!/usr/bin/env bash
# Make D3D11On12 optional in a Dawn checkout.
#
# Dawn's D3D12 backend refuses to start when d3d11.dll does not export
# D3D11On12CreateDevice. Wine and Apple's D3DMetal do not export it, and the
# function is only needed for D3D11 shared-texture interop, which this game does
# not use. Apply from the Dawn source root: sh patch-dawn-d3d11on12.sh
set -euo pipefail

python3 - <<'PY'
from pathlib import Path

platform = Path("src/dawn/native/d3d12/PlatformFunctionsD3D12.cpp")
text = platform.read_text()
old = """    std::string error;
    if (!mD3D11Lib.OpenSystemLibrary(L"d3d11.dll", &error) ||
        !mD3D11Lib.GetProc(&d3d11on12CreateDevice, "D3D11On12CreateDevice", &error)) {
        return DAWN_INTERNAL_ERROR(error.c_str());
    }"""
new = """    std::string error;
    if (!mD3D11Lib.OpenSystemLibrary(L"d3d11.dll", &error) ||
        !mD3D11Lib.GetProc(&d3d11on12CreateDevice, "D3D11On12CreateDevice", &error)) {
        // D3D11On12 is only needed for D3D11 shared-texture interop. Wine and the
        // D3DMetal translator do not export it, so keep D3D12 usable without it.
        d3d11on12CreateDevice = nullptr;
        WarningLog() << "D3D11On12CreateDevice unavailable: " << error;
        return {};
    }"""
if new not in text:
    assert old in text, "PlatformFunctionsD3D12.cpp does not match"
    platform.write_text(text.replace(old, new, 1))
    print("patched PlatformFunctionsD3D12.cpp")
else:
    print("PlatformFunctionsD3D12.cpp already patched")

device = Path("src/dawn/native/d3d12/DeviceD3D12.cpp")
text = device.read_text()
old = """ResultOrError<ComPtr<ID3D11On12Device>> Device::GetOrCreateD3D11On12DeviceInternal() {
    if (mD3d11On12Device == nullptr) {"""
new = """ResultOrError<ComPtr<ID3D11On12Device>> Device::GetOrCreateD3D11On12DeviceInternal() {
    if (GetFunctions()->d3d11on12CreateDevice == nullptr) {
        return DAWN_INTERNAL_ERROR("D3D11On12CreateDevice is not available");
    }
    if (mD3d11On12Device == nullptr) {"""
if new not in text:
    assert old in text, "DeviceD3D12.cpp does not match"
    device.write_text(text.replace(old, new, 1))
    print("patched DeviceD3D12.cpp")
else:
    print("DeviceD3D12.cpp already patched")
PY
