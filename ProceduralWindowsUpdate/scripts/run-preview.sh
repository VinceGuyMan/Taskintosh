#!/bin/bash
set -e
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRATCH_DIR="$(mktemp -d "${TMPDIR:-/tmp}/pwu-preview.XXXXXXXX")"
trap 'rm -rf -- "$SCRATCH_DIR"' EXIT

echo "Building and launching FakeUpdatePreview standalone runner..."
BUILD_ARGS=(--package-path "$DIR" --scratch-path "$SCRATCH_DIR")
swift build "${BUILD_ARGS[@]}" --product FakeUpdatePreview
BIN_DIR="$(swift build "${BUILD_ARGS[@]}" --show-bin-path)"

echo "Launching preview GUI..."
(
    trap 'rm -rf -- "$SCRATCH_DIR"' EXIT
    "$BIN_DIR/FakeUpdatePreview"
) &
trap - EXIT
