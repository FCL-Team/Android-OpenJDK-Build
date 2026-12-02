#!/bin/bash
set -e
. set_devkit_path.sh

export FREETYPE_DIR=$PWD/freetype-$BUILD_FREETYPE_VERSION/build_android-$TARGET_SHORT
export CUPS_DIR=$PWD/cups-2.2.4
export CFLAGS+=" -DLE_STANDALONE"
if [[ "$TARGET_JDK" == "arm" ]]
then
  export CFLAGS+=" -O3 -D__thumb__"
else
  if [[ "$TARGET_JDK" == "x86" ]]; then
     export CFLAGS+=" -O3 -mstackrealign"
  else
     export CFLAGS+=" -O3"
  fi
fi

ln -s -f /usr/include/X11 $ANDROID_INCLUDE/
ln -s -f /usr/include/fontconfig $ANDROID_INCLUDE/
platform_args="--with-toolchain-type=gcc \
  --with-freetype-include=$FREETYPE_DIR/include/freetype2 \
  --with-freetype-lib=$FREETYPE_DIR/lib \
  --build=x86_64-unknown-linux-gnu \
  "
AUTOCONF_x11arg="--x-includes=$ANDROID_INCLUDE/X11"
AUTOCONF_EXTRA_ARGS+="OBJCOPY=$OBJCOPY \
  AR=$AR \
  STRIP=$STRIP \
  "

export BOOT_JDK=$PWD/jdk-20
# clang 15+ reports implicit function declarations as errors. bionic only
# declares posix_spawn() from API 28, which JDK 21's ProcessImpl_md.c still
# probes, so the declaration must stay a warning for the API 21 target.
export CFLAGS+=" -DANDROID -Wno-int-conversion -Wno-error=implicit-function-declaration"
# lld 15+ rejects version scripts that name symbols not present in the final
# image (JDK 21 lists function-local vtables in the libjvm mapfile), while the
# GNU ld that older NDKs emulate only warns about them.
export LDFLAGS+=" -L$PWD/dummy_libs -Wl,--undefined-version"

# Create dummy libraries so we won't have to remove them in OpenJDK makefiles
mkdir -p dummy_libs
ar cru dummy_libs/libpthread.a
ar cru dummy_libs/librt.a
ar cru dummy_libs/libthread_db.a

# fix building libjawt
ln -s -f $CUPS_DIR/cups $ANDROID_INCLUDE/

cd openjdk

# Apply patches. Each fix lives in its own file under patches/, in the
# spirit of termux-packages' per-package patch sets.
#
# The Android patch set is applied with GNU patch instead of git apply:
# the jdk21u branch can drift from the revision the diff was authored
# against, and git apply rejects whole files over minor context offsets
# while patch --fuzz absorbs them.
git reset --hard && git clean -df src/ > /dev/null

# 21.0.5 把这套 OopMapCache 从「只在 STW 阶段被 GC 使用」改成任意线程并发读写，
# 是 21.0.4 → 21.0.5 里唯一动到元数据结构并发协议的一组。按 21.0.5 内的合入顺序
# 重放，用于把该区间的回归拆成独立对照。
#
# 8331771（A2）只是删除 ZGC 里为 OopMapCacheAlloc_lock 加的 ordering workaround，
# 与并发协议本身无关，跳过不影响编译，故未纳入。
patch -p1 --fuzz=6 --no-backup-if-mismatch < ../patches/upstream/A1-8331714.patch
patch -p1 --fuzz=6 --no-backup-if-mismatch < ../patches/upstream/A4-8331573.patch
patch -p1 --fuzz=6 --no-backup-if-mismatch < ../patches/upstream/A3-8317240.patch
patch -p1 --fuzz=6 --no-backup-if-mismatch < ../patches/upstream/A5-8331572.patch
patch -p1 --fuzz=6 --no-backup-if-mismatch < ../patches/upstream/A6-8335007.patch

patch -p1 --fuzz=6 --no-backup-if-mismatch < ../patches/jdk21u_android.diff
# 21.0.2 起 UnixNativeDispatcher.c 引入 statx，bionic 上要跳过 libc 类型定义并补 getgr*_r
patch -p1 --fuzz=6 --no-backup-if-mismatch < ../patches/jdk21u_android_21.0.12.diff
# glibc >= 2.42 exposes the C23 uabs(int), clashing with hotspot's static one
patch -p1 --fuzz=6 --no-backup-if-mismatch < ../patches/jdk21u_c23_uabs.diff
# GitHub runner 的 date 来自 uutils coreutils，--version 输出不含 GNU/BusyBox，
# 21.0.1 的检测会误判为 BSD date 并走 -j 分支，导致 SOURCE_DATE_ISO_8601 为空、
# jmod --date 拿到空值。21.0.8 上游已支持 uutils，这里单独 backport。
patch -p1 --fuzz=6 --no-backup-if-mismatch < ../patches/jdk21u_uutils_date.diff

bash ./configure \
    --with-boot-jdk=$BOOT_JDK \
    --openjdk-target=$TARGET \
    --with-extra-cflags="$CFLAGS" \
    --with-extra-cxxflags="$CFLAGS" \
    --with-extra-ldflags="$LDFLAGS" \
    --disable-precompiled-headers \
    --disable-warnings-as-errors \
    --enable-option-checking=fatal \
    --enable-headless-only=yes \
    --with-jvm-variants=$JVM_VARIANTS \
    --with-jvm-features=-dtrace,-zero,-vm-structs,-epsilongc \
    --with-cups-include=$CUPS_DIR \
    --with-devkit=$TOOLCHAIN \
    --with-native-debug-symbols=external \
    --with-debug-level=$JDK_DEBUG_LEVEL \
    --with-fontconfig-include=$ANDROID_INCLUDE \
    $AUTOCONF_x11arg $AUTOCONF_EXTRA_ARGS \
    --x-libraries=/usr/lib \
        $platform_args || \
error_code=$?
if [[ "$error_code" -ne 0 ]]; then
  echo "\n\nCONFIGURE ERROR $error_code , config.log:"
  cat config.log
  exit $error_code
fi

jobs=${JOBS:-4}

cd build/${JVM_PLATFORM}-${TARGET_JDK}-${JVM_VARIANTS}-${JDK_DEBUG_LEVEL}
make JOBS=$jobs images || \
error_code=$?
if [[ "$error_code" -ne 0 ]]; then
  echo "Build failure, exited with code $error_code. Trying again."
  make JOBS=$jobs images
fi
