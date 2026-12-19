#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SGDK_DIR="${SGDK_DIR:-$SCRIPT_DIR}"
SGDK_BIN="${SGDK_BIN:-$SGDK_DIR/bin}"
BUILD_DIR="${BUILD_DIR:-${TMPDIR:-/tmp}/sgdk-macos-build}"

echo "Building SGDK library..."
echo "-------------------------------------------"
echo "SGDK: $SGDK_DIR"

if ! command -v brew >/dev/null 2>&1; then
    echo "ERROR: Homebrew is not installed."
    exit 1
fi

for formula in make cmake m68k-elf-gcc openjdk; do
    if ! brew list --formula "$formula" >/dev/null 2>&1; then
        echo "Installing $formula..."
        brew install "$formula"
    else
        echo "$formula: already installed"
    fi
done

if ! xcode-select -p >/dev/null 2>&1; then
    echo "ERROR: Xcode Command Line Tools are missing."
    echo "Install them with: xcode-select --install"
    exit 1
fi

if [[ ! -f "$SGDK_DIR/makelib.gen" ]]; then
    echo "ERROR: SGDK/makelib.gen not found."
    echo "Check SGDK_DIR: $SGDK_DIR"
    exit 1
fi

mkdir -p "$SGDK_BIN" "$BUILD_DIR"

for tool in gmake cmake m68k-elf-gcc; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "ERROR: $tool is not available in PATH."
        exit 1
    fi
done

if command -v java >/dev/null 2>&1; then
    JAVA_BIN="$(command -v java)"
elif [[ -x "$(brew --prefix openjdk)/bin/java" ]]; then
    JAVA_BIN="$(brew --prefix openjdk)/bin/java"
else
    echo "ERROR: java is not available in PATH."
    exit 1
fi

if ! m68k-elf-gcc -print-multi-lib | grep -q 'm68000'; then
    echo "ERROR: M68K GCC does not report 68000 support."
    exit 1
fi

echo "Building sjasm..."

cmake \
    -S "$SGDK_DIR/tools/sjasm" \
    -B "$BUILD_DIR/sjasm" \
    -DCMAKE_BUILD_TYPE=Release

cmake --build "$BUILD_DIR/sjasm" --parallel

SJASM_BIN="$(find "$BUILD_DIR/sjasm" -type f -name sjasm -perm -111 -print -quit)"

if [[ -z "$SJASM_BIN" ]]; then
    echo "ERROR: sjasm executable not found after build."
    exit 1
fi

cp "$SJASM_BIN" "$SGDK_BIN/sjasm"
chmod +x "$SGDK_BIN/sjasm"

echo "Building bintos..."

cmake \
    -S "$SGDK_DIR/tools/bintos" \
    -B "$BUILD_DIR/bintos" \
    -DCMAKE_BUILD_TYPE=Release

cmake --build "$BUILD_DIR/bintos" --parallel

BINTOS_BIN="$(find "$BUILD_DIR/bintos" -type f -name bintos -perm -111 -print -quit)"

if [[ -z "$BINTOS_BIN" ]]; then
    echo "ERROR: bintos executable not found after build."
    exit 1
fi

cp "$BINTOS_BIN" "$SGDK_BIN/bintos"
chmod +x "$SGDK_BIN/bintos"

cd "$SGDK_DIR"

gmake -f makelib.gen clean-release
gmake -f makelib.gen \
    CC=m68k-elf-gcc \
    ASMZ80="$SGDK_BIN/sjasm" \
    BINTOS="$SGDK_BIN/bintos" \
    JAVA="$JAVA_BIN -Djava.awt.headless=true" \
    release

gmake -f makelib.gen clean-debug
gmake -f makelib.gen \
    CC=m68k-elf-gcc \
    ASMZ80="$SGDK_BIN/sjasm" \
    BINTOS="$SGDK_BIN/bintos" \
    JAVA="$JAVA_BIN -Djava.awt.headless=true" \
    debug

if [[ ! -s "$SGDK_DIR/lib/libmd.a" ]]; then
    echo "ERROR: libmd.a was not generated."
    exit 1
fi

if [[ ! -s "$SGDK_DIR/lib/libmd_debug.a" ]]; then
    echo "ERROR: libmd_debug.a was not generated."
    exit 1
fi

echo
echo "-------------------------------------------"
echo "SGDK is now ready!"
file "$SGDK_DIR/lib/libmd.a"
file "$SGDK_DIR/lib/libmd_debug.a"
