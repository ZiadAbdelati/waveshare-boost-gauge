#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 || -z ${1:-} ]]; then
    echo "Usage: $0 OUTPUT_DIR" >&2
    exit 2
fi

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
project_dir="$repo_root/apps/android/BoostGauge"
output_dir="$1"

if [[ -z ${JAVA_HOME:-} && "$(uname -s)" == Darwin ]]; then
    JAVA_HOME="$(/usr/libexec/java_home -v 17 2>/dev/null || true)"
    if [[ -z "$JAVA_HOME" ]] && command -v brew >/dev/null 2>&1; then
        JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home"
    fi
fi
if [[ -z ${JAVA_HOME:-} || ! -x "$JAVA_HOME/bin/java" || ! -x "$JAVA_HOME/bin/javac" ]] ||
    ! "$JAVA_HOME/bin/java" -version 2>&1 | grep -E 'version "17([."]|$)' >/dev/null; then
    echo "Set JAVA_HOME to a JDK 17 installation." >&2
    exit 1
fi
export JAVA_HOME

"$project_dir/gradlew" --project-dir "$project_dir" --no-daemon \
    "-Dorg.gradle.java.home=$JAVA_HOME" :app:testDebugUnitTest :app:assembleDebug

mkdir -p "$output_dir"
cp "$project_dir/app/build/outputs/apk/debug/app-debug.apk" \
    "$output_dir/BoostGauge-android-debug.apk"
