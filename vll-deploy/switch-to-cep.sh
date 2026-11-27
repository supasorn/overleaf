#!/usr/bin/env bash
# Switch the Overleaf Toolkit install on this host from stock CE to Overleaf CE+ (yu-i-i/overleaf-cep)
# and set the upload limit. Keeps all data (Mongo/Redis/files) and existing config.
#
# Usage:  sudo bash vll-deploy/switch-to-cep.sh            # do it
#         sudo bash vll-deploy/switch-to-cep.sh --dry-run  # show what would change, change nothing
set -euo pipefail

CEP_IMAGE="overleafcep/sharelatex:6.3.0-ext-v5.1"
UPLOAD_MB=1000
TOOLKIT=/home/support/overleaf-toolkit
CONTAINER=sharelatex
STAMP=$(date +%Y%m%d-%H%M%S)
DRY=0; [[ "${1:-}" == "--dry-run" ]] && DRY=1

[[ $EUID -eq 0 ]] || { echo "Run with sudo" >&2; exit 1; }
cd "$TOOLKIT"
OVR=config/docker-compose.override.yml
ENVF=config/variables.env
[[ -f $ENVF ]] || { echo "missing $ENVF" >&2; exit 1; }

say() { printf '\n== %s\n' "$*"; }

say "Current state"
docker ps --format '{{.Names}}\t{{.Image}}'
cat config/version
OLD_TL=$(docker exec $CONTAINER tlmgr info --only-installed 2>/dev/null | wc -l || echo "?")
echo "TeX Live packages installed in current container: $OLD_TL"

# ---- compute new config files into temp copies ----
TMP=$(mktemp -d)
cp "$ENVF" "$TMP/variables.env"
[[ -f $OVR ]] && cp "$OVR" "$TMP/override.yml"

# variables.env: set MAX_UPLOAD_SIZE (CE+ uses it for both nginx client_max_body_size and the app limit)
if grep -qE '^\s*MAX_UPLOAD_SIZE=' "$TMP/variables.env"; then
  sed -i -E "s/^\s*MAX_UPLOAD_SIZE=.*/MAX_UPLOAD_SIZE=$UPLOAD_MB/" "$TMP/variables.env"
else
  printf '\n# Overleaf CE+: max upload size in MB (nginx + app)\nMAX_UPLOAD_SIZE=%s\n' "$UPLOAD_MB" >> "$TMP/variables.env"
fi

# override.yml: set services.sharelatex.image, preserving everything else (volumes etc.)
python3 -I - "$TMP/override.yml" "$CEP_IMAGE" <<'PY'
import sys, os, re
path, image = sys.argv[1], sys.argv[2]
if not os.path.exists(path):
    open(path, "w").write(f"services:\n    sharelatex:\n        image: {image}\n")
    sys.exit(0)
lines = open(path).read().splitlines()
svc_i = next((i for i, l in enumerate(lines) if re.match(r"^\s+sharelatex:\s*$", l)), None)
if svc_i is None:
    if not any(re.match(r"^services:\s*$", l) for l in lines):
        lines.append("services:")
    si = next(i for i, l in enumerate(lines) if re.match(r"^services:\s*$", l))
    nxt = next((l for l in lines[si+1:] if l.strip() and not l.strip().startswith("#")), "    x")
    n = (len(nxt) - len(nxt.lstrip())) or 4
    lines[si+1:si+1] = [" " * n + "sharelatex:", " " * (2 * n) + f"image: {image}"]
else:
    ind = len(lines[svc_i]) - len(lines[svc_i].lstrip())
    j = svc_i + 1; child = None; img = None
    while j < len(lines):
        l = lines[j]
        if l.strip() and not l.strip().startswith("#"):
            li = len(l) - len(l.lstrip())
            if li <= ind: break
            if child is None: child = li
            if li == child and re.match(r"^\s*image:", l): img = j
        j += 1
    child = child or ind + 4
    if img is not None:
        lines[img] = " " * child + f"image: {image}"
    else:
        lines.insert(svc_i + 1, " " * child + f"image: {image}")
open(path, "w").write("\n".join(lines) + "\n")
PY

say "Planned change: $ENVF"
diff -u "$ENVF" "$TMP/variables.env" | sed -E 's/((SECRET|PASS|KEY|TOKEN)[A-Z_]*=).*/\1<hidden>/' || true
say "Planned change: $OVR"
if [[ -f $OVR ]]; then diff -u "$OVR" "$TMP/override.yml" || true; else echo "(new file)"; cat "$TMP/override.yml"; fi

if (( DRY )); then echo; echo "Dry run: nothing changed."; rm -rf "$TMP"; exit 0; fi

say "Pulling $CEP_IMAGE (Overleaf still running)"
docker pull "$CEP_IMAGE"

say "Saving rollback snapshot of current container as overleaf-pre-cep:$STAMP"
docker commit "$CONTAINER" "overleaf-pre-cep:$STAMP" >/dev/null
cp -a config "config.bak-$STAMP"
echo "Config backed up to $TOOLKIT/config.bak-$STAMP"

say "Writing new config"
cp "$TMP/variables.env" "$ENVF"
cp "$TMP/override.yml" "$OVR"
rm -rf "$TMP"
bin/docker-compose config >/dev/null || {
  echo "Compose config invalid; restoring old config" >&2
  rm -rf config && cp -a "config.bak-$STAMP" config; exit 1; }

say "Recreating Overleaf with CE+ (short downtime)"
bin/up -d

say "Waiting for web to come up"
for i in $(seq 1 60); do
  curl -fs -m 3 http://localhost/status >/dev/null && break; sleep 5
done
curl -s -m 5 http://localhost/status; echo

say "Verification"
docker ps --format '{{.Names}}\t{{.Image}}\t{{.Status}}'
echo -n "nginx: "; docker exec $CONTAINER grep -rh client_max_body_size /etc/nginx 2>/dev/null | sort -u | tr -s ' ' | tr '\n' ' '; echo
echo -n "app maxUploadSize: "
curl -s -m 5 http://localhost/login | grep -oE 'maxUploadSize&quot;:[0-9]+' | grep -oE '[0-9]+$' | awk '{printf "%d MB\n", $1/1048576}'
NEW_TL=$(docker exec $CONTAINER tlmgr info --only-installed 2>/dev/null | wc -l || echo "?")
echo "TeX Live packages: before=$OLD_TL after=$NEW_TL"
if [[ "$OLD_TL" =~ ^[0-9]+$ && "$NEW_TL" =~ ^[0-9]+$ && $NEW_TL -lt $OLD_TL ]]; then
  echo "WARNING: fewer TeX Live packages than before. To install the full scheme (~several GB, slow):"
  echo "  sudo docker exec $CONTAINER tlmgr install scheme-full"
fi

cat <<EOF

Done. To roll back to the previous server exactly as it was:
  cd $TOOLKIT && sudo rm -rf config && sudo cp -a config.bak-$STAMP config
  # and in config/docker-compose.override.yml set image: overleaf-pre-cep:$STAMP
  sudo bin/up -d
EOF
