#!/bin/bash
set -e
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRATCH_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pwu-tests.XXXXXXXX")"
trap 'rm -rf -- "$SCRATCH_DIR"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

echo "Building and running ProceduralWindowsUpdate Test Suite..."
BUILD_ARGS=(--package-path "$DIR" --scratch-path "$SCRATCH_DIR")
swift build "${BUILD_ARGS[@]}" --product ProceduralWindowsUpdateTestRunner
BIN_DIR="$(swift build "${BUILD_ARGS[@]}" --show-bin-path)"
"$BIN_DIR/ProceduralWindowsUpdateTestRunner"
