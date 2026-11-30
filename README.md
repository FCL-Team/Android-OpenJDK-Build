# Android-OpenJDK-Build
 Build and packaging script for building OpenJDK, used for FoldCraftLauncher.

## Branch information
 This branch is used to compile JRE 21 (21.0.13.1) with NDK r27b.

## Setup and Build
 Use Android NDK to build.

### Setup
- Download Android NDK r27b.
- NDK r27b is required: older NDKs (r21, r25c) produce a libjvm whose
  SymbolTable/ConcurrentHashTable path crashes on large class/symbol counts,
  see FCL-Team/FoldCraftLauncher#1889.
- An already extracted NDK can be reused by exporting `FCL_NDK_DIR=<path>`;
  `extract_ndk.sh` is skipped in that case.

### Build
 Run in this directory:
```
export BUILD_FREETYPE_VERSION=[2.6.2/.../2.10.0] # default: 2.10.0
export JDK_DEBUG_LEVEL=[release/fastdebug/slowdebug] # default: release
export JVM_VARIANTS=[client/server] # default: server
export FCL_NDK_DIR=[optional, path to an extracted NDK]

# Setup NDK, run once
./extract_ndk.sh

# Get boot JDK, JDK 20 is needed when building JDK 21.
./get_boot_jdk.sh

# Get CUPS, Freetype and build Freetype
./get_libs.sh
./build_libs.sh

# Clone JDK, run once
./clone_jdk.sh

# Configure JDK and build
./build_jdk.sh

# Pack the built JDK
./remove_jdk_debug_info.sh
./tar_jdk.sh
```
