#!/bin/sh
set -eu
PROJECT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BUILD_DIR="$PROJECT_DIR/.cat-teacher"
mkdir -p "$BUILD_DIR/module-cache" "$BUILD_DIR/tmp"
if [ -x "$BUILD_DIR/cat-teacher" ] && "$BUILD_DIR/cat-teacher" --status; then
    exit 0
fi
TMPDIR="$BUILD_DIR/tmp" CLANG_MODULE_CACHE_PATH="$BUILD_DIR/module-cache" \
    swiftc -module-cache-path "$BUILD_DIR/module-cache" \
    "$PROJECT_DIR/tools/CatTeacher.swift" -o "$BUILD_DIR/cat-teacher"
"$BUILD_DIR/cat-teacher" --check-timer
nohup "$BUILD_DIR/cat-teacher" > "$BUILD_DIR/run.log" 2>&1 < /dev/null &
echo "$!" > "$BUILD_DIR/pid"
sleep 1
"$BUILD_DIR/cat-teacher" --status
