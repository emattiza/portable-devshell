#!/usr/bin/env sh
#
# install.sh — download & run the latest portable-devshell bundle
#
# Usage:
#   curl -fsSL https://raw.githubusercontent.com/<user>/portable-devshell/main/install.sh | sh
#   curl -fsSL https://raw.githubusercontent.com/<user>/portable-devshell/main/install.sh | sh -- hello
#
# Fetches the nix-portable bundle for your architecture and runs it
# with any args you pass.  No Nix, no dependencies.
#
#                   ┌──────────────────────────────┐
#                   │  DANGER: always read scripts  │
#                   │  before piping to sh          │
#                   └──────────────────────────────┘

set -e

# ── Config ────────────────────────────────────────────────
# Change this to your GitHub username/org
REPO="<your-username>/portable-devshell"

# ── Detect architecture ───────────────────────────────────
ARCH="$(uname -m)"
case "$ARCH" in
  x86_64 | amd64)  ARCH="x86_64"   ;;
  aarch64 | arm64) ARCH="aarch64"   ;;
  *)
    echo "Unsupported architecture: $ARCH (bundle only works on Linux x86_64 / aarch64)"
    exit 1
    ;;
esac

# ── Linux check ────────────────────────────────────────
OS="$(uname -s)"
if [ "$OS" != "Linux" ]; then
  echo "portable-devshell bundles are Linux-only. Detected: $OS"
  exit 1
fi

# ── Download the bundle ───────────────────────────────────
BUNDLE_URL="https://github.com/$REPO/releases/latest/download/nix-portable-bundle"

echo "  ↓ downloading portable bundle… ($ARCH)"

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

if command -v curl >/dev/null 2>&1; then
  curl -fsSL -o "$tmpdir/bundle" "$BUNDLE_URL"
elif command -v wget >/dev/null 2>&1; then
  wget -qO "$tmpdir/bundle" "$BUNDLE_URL"
else
  echo "Neither curl nor wget found.  Install one and retry."
  exit 1
fi

chmod +x "$tmpdir/bundle"

echo ""
echo "  🐚 portable-devshell — running bundled command"
echo ""

exec "$tmpdir/bundle" "$@"
