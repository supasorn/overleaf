# CE+ with full TeX Live + \cite{} autocomplete that fuzzy-searches key, author and title.
ARG BASE=overleaf-cep-full:6.3.0-ext-v5.1
FROM ${BASE}
WORKDIR /overleaf

# Refuse to build if the image's source differs from what the patch was written against.
COPY originals.sha256 /tmp/originals.sha256
RUN sha256sum -c /tmp/originals.sha256

COPY files/ /overleaf/

# Rebuild the frontend exactly like the CE+ image build does (server-ce/genScript.js).
RUN cd /overleaf/services/web \
 && export CYPRESS_INSTALL_BINARY=0 \
 && yarn install \
 && yarn run webpack:production \
 && yarn run pyodide:fetch \
 && yarn workspaces focus --all --production \
 && rm -rf /tmp/* /root/.cache
