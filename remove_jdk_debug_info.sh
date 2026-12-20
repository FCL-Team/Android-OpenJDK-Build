#!/bin/bash
set -e

. set_devkit_path.sh

targetpath=openjdk/build/${JVM_PLATFORM}-${TARGET_JDK}-${JVM_VARIANTS}-${JDK_DEBUG_LEVEL}

rm -rf dizout jreout jdkout dSYM-temp
mkdir -p dizout dSYM-temp/{lib,bin}

cp freetype-$BUILD_FREETYPE_VERSION/build_android-$TARGET_SHORT/lib/libfreetype.so $targetpath/images/jdk/lib/

cp -r $targetpath/images/jdk jdkout

export EXTRA_JLINK_OPTION=

if [[ "$TARGET_JDK" == "aarch64" ]] || [[ "$TARGET_JDK" == "x86_64" ]]; then
   echo "Building for aarch64 or x86_64, introducing JVMCI module"
   export EXTRA_JLINK_OPTION=,jdk.internal.vm.ci
fi

# Produce the jre equivalent from the jdk (https://blog.adoptium.net/2021/10/jlink-to-produce-own-runtime/)
# jlink strips native debug symbols with objcopy; the host objcopy cannot read
# the Android aarch64 objects, so point it at the NDK llvm-objcopy.
$targetpath/buildjdk/jdk/bin/jlink \
--module-path=jdkout/jmods \
--add-modules java.base,java.compiler,java.datatransfer,java.desktop,java.instrument,java.logging,java.management,java.management.rmi,java.naming,java.net.http,java.prefs,java.rmi,java.scripting,java.se,java.security.jgss,java.security.sasl,java.sql,java.sql.rowset,java.transaction.xa,java.xml,java.xml.crypto,jdk.accessibility,jdk.charsets,jdk.crypto.cryptoki,jdk.crypto.ec,jdk.dynalink,jdk.httpserver,jdk.jdwp.agent,jdk.jfr,jdk.jsobject,jdk.localedata,jdk.management,jdk.management.agent,jdk.management.jfr,jdk.naming.dns,jdk.naming.rmi,jdk.net,jdk.nio.mapmode,jdk.sctp,jdk.security.auth,jdk.security.jgss,jdk.unsupported,jdk.xml.dom,jdk.zipfs$EXTRA_JLINK_OPTION \
--output jreout \
--strip-native-debug-symbols=exclude-debuginfo-files:objcopy=$OBJCOPY \
--no-man-pages \
--no-header-files \
--release-info=jdkout/release \
--compress=0

cp freetype-$BUILD_FREETYPE_VERSION/build_android-$TARGET_SHORT/lib/libfreetype.so jreout/lib/

find jdkout -name "*.debuginfo" -exec mv {}   dizout/ \;
# external 模式下 native 调试符号生成在 build/<target>/support 下，不在 images 里；
# buildjdk 也会生成同名的 x86_64 版本，所以只从目标构建的 support 里收集 libjvm 的，
# 用于把 hs_err 里的偏移还原成源码行号。
find "$targetpath/support" \( -name "libjvm.debuginfo" -o -name "jvm.debuginfo" \) -exec cp {} dizout/ \; || true

find jdkout -name "*.dSYM"  | xargs -- rm -rf
