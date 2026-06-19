#!/bin/bash
set -euo pipefail

# ────────────────────────────────────────────────────────────
# Transmute — GitHub Release Script
# ────────────────────────────────────────────────────────────
# Prerequisites:
#   - GitHub CLI (`brew install gh`) and authenticated (`gh auth login`)
#   - Xcode / Swift toolchain
#
# Usage:
#   ./release.sh <version>
#
# Example:
#   ./release.sh 1.0.0
#
# This script:
#   1. Builds the app (ad-hoc signing, no notarization yet)
#   2. Zips the .app bundle
#   3. Tags the commit and pushes
#   4. Creates a GitHub release with the zip attached
# ────────────────────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

VERSION="${1:-}"
APP_NAME="Transmute"
APP_PATH=".build/${APP_NAME}.app"
ZIP_NAME="Transmute-${VERSION}.zip"

# ── Validate ─────────────────────────────────────────────
if [ -z "$VERSION" ]; then
    echo "❌  Usage: $0 <version>"
    echo "    e.g. $0 1.0.0"
    exit 1
fi

if ! command -v gh &>/dev/null; then
    echo "❌  GitHub CLI (gh) not found. Install with: brew install gh"
    exit 1
fi

if ! gh auth status &>/dev/null; then
    echo "❌  Not authenticated with GitHub. Run: gh auth login"
    exit 1
fi

# Ensure working tree is clean
if [ -n "$(git status --porcelain)" ]; then
    echo "❌  Working tree is dirty. Commit or stash changes before releasing."
    exit 1
fi

echo "🚀  Preparing release v${VERSION} for ${APP_NAME}"
echo ""

# ── Build ────────────────────────────────────────────────
echo "📦  Building app (ad-hoc)..."
./build-app.sh
echo ""

if [ ! -d "$APP_PATH" ]; then
    echo "❌  Build failed — app bundle not found at $APP_PATH"
    exit 1
fi

# ── Zip ──────────────────────────────────────────────────
echo "🗜   Creating ${ZIP_NAME}..."
ditto -c -k --sequesterRsrc --keepParent "$APP_PATH" "$ZIP_NAME"
echo "    ✅  $(du -sh "$ZIP_NAME" | cut -f1)"
echo ""

# ── Tag ──────────────────────────────────────────────────
TAG="v${VERSION}"
if git rev-parse "$TAG" >/dev/null 2>&1; then
    echo "⚠️   Tag ${TAG} already exists. Skipping tag creation."
else
    echo "🏷   Tagging ${TAG}..."
    git tag -a "$TAG" -m "Release ${TAG}"
    git push origin "$TAG"
    echo "    ✅  Tag pushed"
fi
echo ""

# ── GitHub Release ───────────────────────────────────────
echo "📋  Creating GitHub release..."
RELEASE_NOTES="Release ${TAG}

**Transmute** — live converter for YAML, JSON, TOML, and TOON on macOS.

### Installation
1. Download \`${ZIP_NAME}\`
2. Unzip and drag \`${APP_NAME}.app\` to \`/Applications/\`
3. Right-click → Open (to bypass Gatekeeper for ad-hoc builds)

### Changes
See [commits](https://github.com/nyteshade/Transmute/commits/main) for details."

gh release create "$TAG" \
    --title "${APP_NAME} ${TAG}" \
    --notes "$RELEASE_NOTES" \
    "$ZIP_NAME"

echo ""
echo "✅  Release ${TAG} published!"
echo "    ${ZIP_NAME} attached as a release asset"
echo ""
echo "📎  ${ZIP_NAME} left in working directory for inspection"
