#!/usr/bin/env bash
# Rebuild TeX formats, font maps and file index inside the running Overleaf container.
#
# Needed because the Toolkit mounts a persistent host folder over
# /usr/local/texlive/<year>/texmf-var, which hides the formats baked into the image.
# After any TeX Live update in the image, the old formats there cause
# "Mismatched LaTeX support files detected".
#
# Usage: sudo bash refresh-texlive.sh [container]     (default: sharelatex)
set -uo pipefail

C="${1:-sharelatex}"
[[ $EUID -eq 0 ]] || { echo "Run with sudo" >&2; exit 1; }

echo "== Rebuilding TeX formats (fmtutil-sys --all, a minute or two)"
if ! docker exec "$C" fmtutil-sys --all > /tmp/fmtutil.log 2>&1; then
  echo "fmtutil-sys reported failures (often harmless for rarely used formats):"
  grep -iE 'error|fail' /tmp/fmtutil.log | tail -15
fi

echo "== Refreshing font maps (updmap-sys)"
docker exec "$C" updmap-sys > /dev/null 2>&1 || echo "updmap-sys failed"

echo "== Refreshing file index (mktexlsr)"
docker exec "$C" mktexlsr > /dev/null 2>&1 || echo "mktexlsr failed"

echo "== Test compile (pdflatex + expl3)"
if docker exec "$C" sh -c 'd=$(mktemp -d) && cd "$d" &&
    printf "%s\n" "\\documentclass{article}" "\\usepackage{expl3}" "\\usepackage{eso-pic}" \
      "\\begin{document}ok\\end{document}" > t.tex &&
    pdflatex -interaction=nonstopmode -halt-on-error t.tex > log.txt 2>&1;
    rc=$?; grep -m3 "^!" log.txt; rm -rf "$d"; exit $rc'; then
  echo "OK: test document compiled"
else
  echo "FAILED: test document did not compile (errors above)"
  exit 1
fi
