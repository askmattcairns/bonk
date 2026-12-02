#!/bin/sh
# Builds Release, then installs Bonk.app into /Applications and the bonk CLI
# into $BONK_CLI_DIR (default ~/.local/bin). Quits a running Bonk first and
# moves the old app to the Trash rather than deleting it.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
PRODUCTS="$ROOT/build/DerivedData/Build/Products/Release"
CLI_DIR=${BONK_CLI_DIR:-"$HOME/.local/bin"}

"$ROOT/scripts/build-release.sh"

if pgrep -x Bonk >/dev/null; then
    echo "Quitting running Bonk..."
    pkill -x Bonk || true
    while pgrep -x Bonk >/dev/null; do sleep 0.2; done
fi

if [ -e /Applications/Bonk.app ]; then
    old="$HOME/.Trash/Bonk $(date +%Y-%m-%d\ %H.%M.%S).app"
    echo "Moving old /Applications/Bonk.app to the Trash"
    mv /Applications/Bonk.app "$old"
fi
ditto "$PRODUCTS/Bonk.app" /Applications/Bonk.app
echo "Installed /Applications/Bonk.app"

mkdir -p "$CLI_DIR"
cp "$PRODUCTS/bonk" "$CLI_DIR/bonk"
echo "Installed $CLI_DIR/bonk"
case ":$PATH:" in
    *":$CLI_DIR:"*) ;;
    *) echo "Note: $CLI_DIR is not on your PATH. Add it to use 'bonk' from a shell." ;;
esac

open /Applications/Bonk.app
