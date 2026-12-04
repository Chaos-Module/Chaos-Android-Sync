#!/bin/bash
# Chaos 制作台 — Android 构建脚本
#
# 本机条件(踩过的坑都固化在这里):
#   1. dl.google.com / maven.google.com 不可达 → 仓库走阿里云镜像, 且必须 --offline
#   2. SDK 是手动解包的 → 写死 buildToolsVersion, 并传 -Pflutter.androidSdkRoot
#   3. NDK 从腾讯镜像下的 r28c(= 28.2.13676358) → 传 -Pflutter.installedNdkVersions
#      让 Flutter 的 Gradle 插件认为 NDK 已装, 不走它那条假 CMake 通道; 同时 strip 需要真的 llvm-strip
#   4. 离线缓存里只有 arm64 的引擎 → 只构建 android-arm64
#   5. 可通过 CHAOS_FLUTTER_MAVEN 指定 Flutter 引擎的本地 Maven 镜像。

set -euo pipefail
cd "$(dirname "$0")/.."

MODE="${1:-debug}"   # debug | release

SDK_ROOT="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [[ -z "$SDK_ROOT" ]]; then
  echo '请设置 ANDROID_HOME 或 ANDROID_SDK_ROOT。' >&2
  exit 2
fi
NDK_VER="28.2.13676358"
AAPT2="$SDK_ROOT/build-tools/36.0.0/aapt2"
if [[ -f "$AAPT2.exe" ]]; then AAPT2="$AAPT2.exe"; fi
if [[ ! -f "$AAPT2" ]]; then
  echo "Android SDK 缺少 Build Tools 36.0.0 中的 aapt2。" >&2
  exit 2
fi

case "$MODE" in
  debug)   TASK=assembleDebug ;;
  release) TASK=assembleRelease ;;
  *) echo "用法: tool/build_apk.sh [debug|release]" >&2; exit 2 ;;
esac

cd android
./gradlew "$TASK" \
  --offline \
  --console=plain \
  -Ptarget-platform=android-arm64 \
  "-Pandroid.aapt2FromMavenOverride=$AAPT2" \
  -Pflutter.androidSdkRoot="$SDK_ROOT" \
  -Pflutter.installedNdkVersions="$NDK_VER"

cd ..
echo
ls -la build/app/outputs/flutter-apk/*.apk 2>/dev/null || echo "没有产出 APK"
