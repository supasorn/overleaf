#!/usr/bin/env bash
# Build overleaf-cep-cite:6.3.0-ext-v5.1 (CE+ + full TeX Live + cite title/author search)
# and switch the Toolkit to it.   Usage: sudo bash ~/overleaf-cite-search/build-and-switch.sh
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/.." && pwd)
# Files this build overlays onto the CE+ image (taken from this repo's source tree)
PATCHED=(
  services/web/frontend/js/features/source-editor/languages/latex/completions/references.ts
  services/web/frontend/js/features/source-editor/languages/latex/complete.ts
  services/web/frontend/js/features/ide-react/context/references-context.tsx
  services/web/frontend/js/features/ide-react/references/reference-details.ts
)
BASE="overleaf-cep-full:6.3.0-ext-v5.1"
NEW="overleaf-cep-cite:6.3.0-ext-v5.1"
TOOLKIT=/home/support/overleaf-toolkit
OVR=$TOOLKIT/config/docker-compose.override.yml
STAMP=$(date +%Y%m%d-%H%M%S)

[[ $EUID -eq 0 ]] || { echo "Run with sudo" >&2; exit 1; }
grep -qE "image: ($BASE|$NEW)\s*$" "$OVR" || { echo "Expected 'image: $BASE' or '$NEW' in $OVR; not changing anything." >&2; exit 1; }

echo "== Building $NEW (rebuilds the frontend; ~10-20 min; Overleaf stays up)"
CTX=$(mktemp -d)
trap 'rm -rf "$CTX"' EXIT
cp "$HERE/Dockerfile" "$HERE/originals.sha256" "$CTX/"
for f in "${PATCHED[@]}"; do mkdir -p "$CTX/files/$(dirname "$f")"; cp "$REPO/$f" "$CTX/files/$f"; done
docker build --build-arg BASE="$BASE" -t "$NEW" "$CTX"

echo "== Switching override to $NEW"
cp -a "$OVR" "$OVR.bak-$STAMP"
sed -i -E "s#image: ($BASE|$NEW)\s*\$#image: $NEW#" "$OVR"
cd "$TOOLKIT"
bin/docker-compose config >/dev/null || { cp -a "$OVR.bak-$STAMP" "$OVR"; echo "invalid config, reverted" >&2; exit 1; }
bin/up -d

for i in $(seq 1 60); do curl -fs -m 3 http://localhost/status >/dev/null && break; sleep 5; done
echo "== Refreshing TeX formats in the persistent texmf-var mount"
bash "$HERE/refresh-texlive.sh" sharelatex || echo "WARNING: TeX refresh/test failed; see above"

echo "== Verification"
docker ps --format '{{.Names}}\t{{.Image}}\t{{.Status}}'
curl -s -m 5 http://localhost/status; echo
echo "Rollback: sudo cp $OVR.bak-$STAMP $OVR && cd $TOOLKIT && sudo bin/up -d"
