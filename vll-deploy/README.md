# VLL Overleaf deployment

This branch is [Overleaf CE+](https://github.com/yu-i-i/overleaf-cep) `v6.3.0-ext-v5.1`
plus one change: the `\cite{}` autocomplete fuzzy-searches each entry's **key, title and
author surnames**, highlights the matched characters, and inserts only the key. Each option
is shown as one line: `key · Title · Surnames Year`.

Changed files:

- `services/web/frontend/js/features/source-editor/languages/latex/completions/references.ts`
- `services/web/frontend/js/features/source-editor/languages/latex/complete.ts`
- `services/web/frontend/js/features/ide-react/context/references-context.tsx`
- `services/web/frontend/js/features/ide-react/references/reference-details.ts` (new)

## Scripts

All scripts assume an [Overleaf Toolkit](https://github.com/overleaf/toolkit) install at
`/home/support/overleaf-toolkit`. Run each one with `sudo` from a checkout of this repo,
e.g. `sudo bash vll-deploy/backup.sh`. Each script that switches images keeps a copy of the
config first and prints the rollback command when it finishes.

| Script | What it does |
|---|---|
| `backup.sh [DEST]` | Offline backup. Stops Overleaf, tars `data/` (Mongo, Redis, files), `config/` and `overleaf-persistent/` into `DEST` (default `/home/support/overleaf-backups`), verifies the archive and restarts Overleaf. |
| `switch-to-cep.sh [--dry-run]` | One-time switch from stock CE to the CE+ image `overleafcep/sharelatex:6.3.0-ext-v5.1`. Sets `MAX_UPLOAD_SIZE=1000` (MB) and saves a rollback snapshot of the old container. |
| `build-texlive-full.sh` | Builds `overleaf-cep-full:6.3.0-ext-v5.1`, which is CE+ plus TeX Live `scheme-full`, and switches to it. Takes roughly 30–90 minutes. |
| `build-and-switch.sh` | Layers the cite-search change onto `overleaf-cep-full`, rebuilds the frontend, and switches to the result, `overleaf-cep-cite:6.3.0-ext-v5.1`. Takes roughly 10–20 minutes. |
| `refresh-texlive.sh` | Rebuilds TeX formats, font maps and the file index inside the running container, then test-compiles a small document. The build scripts run this automatically. |

### Fresh install, in order

1. Install Overleaf with the Toolkit at the version CE+ is based on (6.3.0).
2. Run `backup.sh`.
3. Run `switch-to-cep.sh`.
4. Run `build-texlive-full.sh`.
5. Run `build-and-switch.sh`.

### After changing the cite-search code

Run `build-and-switch.sh` again. It always builds from `overleaf-cep-full`.

## Notes

- **`refresh-texlive.sh` exists because of a mount.** The Toolkit override mounts
  `/home/support/overleaf-persistent/texlive-var` over the container's `texmf-var`, which hides
  the TeX formats built into the image. Without the refresh, every TeX Live update produces the
  compile error "Mismatched LaTeX support files detected".
- **Upload limit behind the tunnel.** Uploads through the Cloudflare quick tunnel are capped at
  about 100 MB by Cloudflare, regardless of `MAX_UPLOAD_SIZE`.
- **Base image check.** `build-and-switch.sh` refuses to build if the base image's source files
  don't match `originals.sha256`, i.e. if the base image has changed since the patch was written.
