#!/usr/bin/env bash
# Install obsidian-vault into ~/.local (no root needed).
set -euo pipefail
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BINDIR="${BINDIR:-$HOME/.local/bin}"
APPDIR="${APPDIR:-$HOME/.local/share/applications}"

command -v gocryptfs >/dev/null || { echo "gocryptfs is not installed" >&2; exit 1; }

mkdir -p "$BINDIR" "$APPDIR"
install -m755 "$SRC"/bin/obsidian-vault "$SRC"/bin/vault-lock "$SRC"/bin/vault-migrate "$BINDIR"/
sed "s|@BINDIR@|$BINDIR|" "$SRC"/share/applications/obsidian-vault.desktop.in \
  > "$APPDIR"/obsidian-vault.desktop
command -v update-desktop-database >/dev/null && update-desktop-database "$APPDIR" || true

echo "installed to $BINDIR"
case ":$PATH:" in *":$BINDIR:"*) ;; *) echo "note: $BINDIR is not on your PATH" >&2 ;; esac
