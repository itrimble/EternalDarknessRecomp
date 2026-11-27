# CMake toolchain: Windows x86-64 (MSVC ABI) from macOS, using xwin's CRT/SDK.
#
#   xwin --accept-license splat --output /opt/xwin
#   brew install llvm               # for clang-cl, lld, llvm-rc
#   cmake -S . -B build-win -G Ninja \
#     -DCMAKE_TOOLCHAIN_FILE=tools/win/toolchain-xwin.cmake \
#     -DXWIN_DIR=/opt/xwin -DCMAKE_BUILD_TYPE=Release
#
# This is the path that produces a Windows binary on this Mac. It cannot run it:
# Wine gives Dawn no Direct3D 12 adapter (it falls back to the null backend),
# so the binary needs a Windows machine or VM to do anything. See README.txt.
set(CMAKE_SYSTEM_NAME Windows)
set(CMAKE_SYSTEM_PROCESSOR x86_64)

set(XWIN_DIR "$ENV{XWIN_DIR}" CACHE PATH "xwin splat output (crt/ and sdk/)")
if(NOT XWIN_DIR)
    message(FATAL_ERROR "Set -DXWIN_DIR=/path/to/xwin (the directory holding crt/ and sdk/).")
endif()
foreach(part crt/include sdk/include/ucrt sdk/include/um sdk/include/shared)
    if(NOT EXISTS "${XWIN_DIR}/${part}")
        message(FATAL_ERROR "${XWIN_DIR}/${part} is missing: is XWIN_DIR a splat output?")
    endif()
endforeach()

# clang-cl from Homebrew's llvm, or Apple's clang in clang-cl mode.
find_program(XWIN_CLANG_CL NAMES clang-cl HINTS /opt/homebrew/opt/llvm/bin)
if(NOT XWIN_CLANG_CL)
    find_program(XWIN_CLANG NAMES clang HINTS /opt/homebrew/opt/llvm/bin /usr/bin)
    if(NOT XWIN_CLANG)
        message(FATAL_ERROR "No clang-cl or clang found; brew install llvm.")
    endif()
    set(XWIN_CLANG_CL "${XWIN_CLANG} --driver-mode=cl")
endif()
set(CMAKE_C_COMPILER "${XWIN_CLANG_CL}")
set(CMAKE_CXX_COMPILER "${XWIN_CLANG_CL}")

find_program(XWIN_LLD NAMES lld-link HINTS /opt/homebrew/opt/llvm/bin)
find_program(XWIN_RC NAMES llvm-rc HINTS /opt/homebrew/opt/llvm/bin)
find_program(XWIN_MT NAMES llvm-mt HINTS /opt/homebrew/opt/llvm/bin)

set(_includes
    "-imsvc${XWIN_DIR}/crt/include"
    "-imsvc${XWIN_DIR}/sdk/include/ucrt"
    "-imsvc${XWIN_DIR}/sdk/include/um"
    "-imsvc${XWIN_DIR}/sdk/include/shared")
set(_libs
    "/LIBPATH:${XWIN_DIR}/crt/lib/x86_64"
    "/LIBPATH:${XWIN_DIR}/sdk/lib/ucrt/x86_64"
    "/LIBPATH:${XWIN_DIR}/sdk/lib/um/x86_64")

string(REPLACE ";" " " _includes "${_includes}")
string(REPLACE ";" " " _libs "${_libs}")

set(CMAKE_C_FLAGS_INIT "${_includes} -fms-extensions -fms-compatibility")
set(CMAKE_CXX_FLAGS_INIT "${_includes} -fms-extensions -fms-compatibility -fdelayed-template-parsing")
set(CMAKE_EXE_LINKER_FLAGS_INIT "${_libs}")
set(CMAKE_SHARED_LINKER_FLAGS_INIT "${_libs}")

if(XWIN_LLD)
    set(CMAKE_LINKER "${XWIN_LLD}")
    string(APPEND CMAKE_EXE_LINKER_FLAGS_INIT " -fuse-ld=lld")
endif()
if(XWIN_RC)
    set(CMAKE_RC_COMPILER "${XWIN_RC}")
endif()
if(XWIN_MT)
    set(CMAKE_MT "${XWIN_MT}")
endif()

# Static CRT keeps the package to one executable plus the DLLs SDL and Dawn need.
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded" CACHE STRING "")

# Host tools (the disc translator) run on the Mac; target libraries come from xwin.
set(CMAKE_FIND_ROOT_PATH "${XWIN_DIR}")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY BOTH)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE BOTH)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE BOTH)
