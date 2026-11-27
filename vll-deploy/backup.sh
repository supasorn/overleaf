#!/usr/bin/env bash
# Offline backup of the Overleaf Toolkit install on this host.
# Stops Overleaf (and Mongo/Redis), tars data + config + persistent dir, restarts.
# Usage: sudo bash vll-deploy/backup.sh [DEST_DIR]
set -euo pipefail

TOOLKIT=/home/support/overleaf-toolkit
PERSIST=/home/support/overleaf-persistent
DEST="${1:-/home/support/overleaf-backups}"
STAMP=$(date +%Y%m%d-%H%M%S)
OUT="$DEST/overleaf-$STAMP.tar.gz"

[[ $EUID -eq 0 ]] || { echo "Run with sudo" >&2; exit 1; }
cd "$TOOLKIT"

mkdir -p "$DEST"
chmod 700 "$DEST"

echo "== Data size:"
du -sh data/* "$PERSIST" 2>/dev/null || true
df -h "$DEST" | tail -1

echo "== Recording running images and config version"
docker ps --format '{{.Names}}\t{{.Image}}' > "$DEST/overleaf-$STAMP.images.txt"
cat config/version >> "$DEST/overleaf-$STAMP.images.txt" 2>/dev/null || true

restart() { echo "== Starting Overleaf again"; cd "$TOOLKIT" && bin/up -d; }
trap restart EXIT

echo "== Stopping Overleaf (flushes pending edits to Mongo)"
bin/stop

echo "== Writing $OUT"
COMPRESS=gzip; command -v pigz >/dev/null && COMPRESS=pigz
tar -C /home/support -cf - overleaf-toolkit/data overleaf-toolkit/config overleaf-persistent \
  | $COMPRESS > "$OUT"
chmod 600 "$OUT"

echo "== Verifying archive"
$COMPRESS -t "$OUT"
ls -lh "$OUT"
sha256sum "$OUT" > "$OUT.sha256"
echo "== Backup done: $OUT"
# trap restarts Overleaf
