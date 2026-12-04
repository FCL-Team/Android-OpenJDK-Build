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
   export EXTRA_JLINK_OPTION=,jdk.internal.vm.ci,jdk.internal.jvmstat,jdk.internal.ed,jdk.internal.le,jdk.internal.md,jdk.internal.opt
fi

export JLINK_STRIP_ARG="--strip-native-debug-symbols=exclude-debuginfo-files:objcopy=${OBJCOPY}"

# jmods 里的 java.lang.invoke *Holder 类只有空壳构造器，预生成方法由 jlink 的
# --generate-jli-classes 插件在生成镜像时按 trace 填充。buildjdk 的 jdk.jlink
# 不带本构建生成的默认 trace，且 jlink 对不存在的 trace 会静默跳过，导致生成的
# JRE 缺失全部 Holder 方法（LWJGL 3.4.1 FFM 绑定等依赖 MethodHandle 的路径会受影响）。
JLI_TRACE=$targetpath/support/link_opt/default_jli_trace.txt
if [[ ! -f "$JLI_TRACE" ]]; then
  echo "ERROR: JLI trace not found: $JLI_TRACE (ENABLE_GENERATE_CLASSLIST must be enabled)" >&2
  exit 1
fi

# Produce the jre equivalent from the jdk (https://blog.adoptium.net/2021/10/jlink-to-produce-own-runtime/)
$targetpath/buildjdk/jdk/bin/jlink \
--generate-jli-classes=@$JLI_TRACE \
--module-path=jdkout/jmods \
--add-modules java.base,java.compiler,java.datatransfer,java.desktop,java.instrument,java.logging,java.management,java.management.rmi,java.naming,java.net.http,java.prefs,java.rmi,java.scripting,java.se,java.security.jgss,java.security.sasl,java.sql,java.sql.rowset,java.transaction.xa,java.xml,java.xml.crypto,jdk.accessibility,jdk.charsets,jdk.crypto.cryptoki,jdk.crypto.ec,jdk.dynalink,jdk.editpad,jdk.httpserver,jdk.jdwp.agent,jdk.jfr,jdk.jsobject,jdk.localedata,jdk.management,jdk.management.agent,jdk.management.jfr,jdk.naming.dns,jdk.naming.rmi,jdk.net,jdk.nio.mapmode,jdk.sctp,jdk.security.auth,jdk.security.jgss,jdk.unsupported,jdk.xml.dom,jdk.zipfs,jdk.hotspot.agent,jdk.incubator.vector$EXTRA_JLINK_OPTION \
--output jreout \
$JLINK_STRIP_ARG \
--no-man-pages \
--no-header-files \
--release-info=jdkout/release \
--compress=0

cp freetype-$BUILD_FREETYPE_VERSION/build_android-$TARGET_SHORT/lib/libfreetype.so jreout/lib/
cp awt_xawt/libawt_xawt.so jreout/lib/

find jdkout -name "*.debuginfo" -exec mv {}   dizout/ \;

find jdkout -name "*.dSYM"  | xargs -- rm -rf