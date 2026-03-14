#!/bin/bash
# build-dmg.sh — builds DayClose-<version>.dmg from an Xcode export
#
# Prerequisites:
#   brew install create-dmg
#
# Usage:
#   ./scripts/build-dmg.sh [path/to/DayClose.app]
#
# If no path is given, defaults to ~/Desktop/DayClose-export/DayClose.app

set -euo pipefail

# ── Config ────────────────────────────────────────────────────────────────────
APP_PATH="${1:-$HOME/Desktop/DayClose-export/DayClose.app}"
VERSION=$(defaults read "$APP_PATH/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null || echo "1.0.0")
DMG_NAME="DayClose-${VERSION}.dmg"
RELEASE_DIR="$(mktemp -d)/DayClose-release"
VOLICON="$APP_PATH/Contents/Resources/AppIcon.icns"

# ── Validate ──────────────────────────────────────────────────────────────────
if [ ! -d "$APP_PATH" ]; then
  echo "❌  App not found at: $APP_PATH"
  echo ""
  echo "Steps to export from Xcode:"
  echo "  1. Product → Archive"
  echo "  2. Distribute App → Copy App"
  echo "  3. Export to ~/Desktop/DayClose-export/"
  exit 1
fi

if ! command -v create-dmg &>/dev/null; then
  echo "❌  create-dmg not found. Install with: brew install create-dmg"
  exit 1
fi

# ── Prepare staging folder ────────────────────────────────────────────────────
echo "📦  Staging release folder…"
mkdir -p "$RELEASE_DIR"
cp -R "$APP_PATH" "$RELEASE_DIR/"

# ── Build DMG ─────────────────────────────────────────────────────────────────
echo "💿  Building $DMG_NAME…"

DMG_ARGS=(
  --volname "DayClose"
  --window-pos 200 120
  --window-size 800 400
  --icon-size 100
  --icon "DayClose.app" 200 190
  --hide-extension "DayClose.app"
  --app-drop-link 600 185
)

# Only add volicon if .icns exists
if [ -f "$VOLICON" ]; then
  DMG_ARGS+=(--volicon "$VOLICON")
fi

create-dmg "${DMG_ARGS[@]}" "$DMG_NAME" "$RELEASE_DIR/"

echo ""
echo "✅  Done: $(pwd)/$DMG_NAME"
echo ""
echo "Next: create the GitHub release with:"
echo "  gh release create v${VERSION} ${DMG_NAME} \\"
echo "    --title \"DayClose ${VERSION}\" \\"
echo "    --notes-file release-notes.md"
