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

## Deploy (Overleaf Toolkit host)

Prerequisite: image `overleaf-cep-full:6.3.0-ext-v5.1`, which is
`overleafcep/sharelatex:6.3.0-ext-v5.1` plus TeX Live `scheme-full`.

```
sudo bash vll-deploy/build-and-switch.sh
```

The script:

1. Layers the changed files onto `overleaf-cep-full`.
2. Rebuilds the frontend with webpack, tagging the result `overleaf-cep-cite:6.3.0-ext-v5.1`.
3. Points `config/docker-compose.override.yml` at the new image and restarts Overleaf.

The build refuses to run if the image's original source files don't match
`originals.sha256`, i.e. if the base image has changed since the patch was written.

The script prints the rollback command at the end.
