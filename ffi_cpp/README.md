# ffi_cpp — Optional C++ FFI Integration Guide

## Overview
Kestrel exposes a small C ABI via `ffi_cpp`. Use this header (`include/kestrel_ffi.h`) to declare and call native functions from Rust/C++.

## Quick Start

### 1. Include the header
```cpp
#include "kestrel_ffi.h"
```

### 2. Declare your structures
```cpp
struct MyFrameDesc;          // matches KestrelFrameDesc
struct MyAudioBlock;         // matches KestrelAudioBlock
```

### 3. Call the API
```cpp
KestrelFrameDesc myFrame = {0};
uint32_t ver = kestrel_abi_version(); // returns KESTREL_FFI_ABI_VERSION (uint32_t)
int32_t rc = kestrel_decode_frame("input.mp4", 0, &myFrame); // fills myFrame
int32_t init_rc = kestrel_plugin_init(ver); // initialize plugin with host ABI version
```

### 3. Offline Audio
Use `add_sfx` + `apply_filter` to load procedural SFX and apply EQ/Compressor/Reverb before decoding frames.

### 4. Python Bridge
The `ai_bridge_py` stubs map these C calls to Python methods on the bridge object.

---

**Notes**
- All functions are declared `extern "C"` so no name mangling.
- On Linux, link against the Kestrel native library (`libkestrel.so`).
- Optional: FFmpeg integration via `ffmpeg_load()` (not exposed yet).
