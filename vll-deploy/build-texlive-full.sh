#!/usr/bin/env bash
# Build a CE+ image with full TeX Live (scheme-full) and switch the Toolkit to it.
# Usage: sudo bash vll-deploy/build-texlive-full.sh
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)

BASE="overleafcep/sharelatex:6.3.0-ext-v5.1"
FULL="overleaf-cep-full:6.3.0-ext-v5.1"
TOOLKIT=/home/support/overleaf-toolkit
OVR=$TOOLKIT/config/docker-compose.override.yml
BUILD=/home/support/overleaf-cep-full-build
STAMP=$(date +%Y%m%d-%H%M%S)

[[ $EUID -eq 0 ]] || { echo "Run with sudo" >&2; exit 1; }
grep -q "image: $BASE" "$OVR" || { echo "Expected 'image: $BASE' in $OVR; not changing anything." >&2; exit 1; }

mkdir -p "$BUILD"
cat > "$BUILD/Dockerfile" <<EOF
FROM $BASE
# Full TeX Live, like the old overleaf-with-comments image. Uses the image's own TeX Live year.
RUN tlmgr option repository https://mirror.ctan.org/systems/texlive/tlnet \\
 && tlmgr update --self --all \\
 && tlmgr install scheme-full \\
 && fmtutil-sys --all >/dev/null \\
 && tlmgr path add \\
 && rm -rf /usr/local/texlive/*/tlpkg/backups/* /tmp/*
EOF

echo "== TeX Live year in base image:"
docker run --rm --entrypoint sh "$BASE" -c 'ls -d /usr/local/texlive/20*; tlmgr --version | tail -1'

echo "== Building $FULL (takes a while: downloads several GB; Overleaf stays up meanwhile)"
docker build -t "$FULL" "$BUILD"

echo "== Switching override to $FULL"
cp -a "$OVR" "$OVR.bak-$STAMP"
sed -i "s#image: $BASE#image: $FULL#" "$OVR"
cd "$TOOLKIT"
bin/docker-compose config >/dev/null || { cp -a "$OVR.bak-$STAMP" "$OVR"; echo "invalid config, reverted" >&2; exit 1; }
bin/up -d

for i in $(seq 1 60); do curl -fs -m 3 http://localhost/status >/dev/null && break; sleep 5; done
echo "== Refreshing TeX formats in the persistent texmf-var mount"
bash "$HERE/refresh-texlive.sh" sharelatex || echo "WARNING: TeX refresh/test failed; see above"

echo "== Verification"
docker ps --format '{{.Names}}\t{{.Image}}\t{{.Status}}'
echo -n "TeX Live packages installed: "; docker exec sharelatex tlmgr info --only-installed 2>/dev/null | wc -l
echo -n "eso-pic.sty: "; docker exec sharelatex kpsewhich eso-pic.sty || echo MISSING
echo "Rollback: sudo cp $OVR.bak-$STAMP $OVR && cd $TOOLKIT && sudo bin/up -d"
