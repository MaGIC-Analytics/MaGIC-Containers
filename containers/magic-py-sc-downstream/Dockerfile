# magic-py-sc-downstream: the single-cell downstream tier on magic-py-gpu-base 1.1.0. decoupler,
# LIANA+, scVelo, CellRank, inferCNVpy, scirpy and Dandelion with IgBLAST and BLAST, plotly and
# itables, its own Jupyter kernel, and bundled reference tables under /opt/magic/data/. No RAPIDS.
#
# conda packages come from environment.lock.txt: the base's 242 package lines first, unchanged,
# then the lines this image adds. The build checks that the base image's environment equals that
# first block, installs only the added lines (no solver, no GPU needed) and checks that the
# result equals the whole lock. PyPI-only packages come from requirements.pip.lock.txt,
# hash-pinned, --no-deps; the five source archives are built with --no-build-isolation (their
# build backend, setuptools, comes from the conda layer) and everything else is a wheel. The
# build fails unless `pip check` passes. See README.md.
#
# Build (host network: the default bridge has no DNS on the workstation):
#   docker build --network=host -t ghcr.io/magic-analytics/magic-py-sc-downstream:$(cat VERSION) .

# The base is pinned by tag and by its registry digest (both stages below); the digest is
# recorded in the label org.opencontainers.image.base.digest, and tests/smoke.sh fails its check
# base_digest_pinned without it (README.md, "Base image").
ARG MAGIC_BASE_DIGEST="sha256:7a5aaeacc8675533b27079a29430b2a239cd640f0f8e07899547d2b33b25c01b"

# ---------------------------------------------------------------------------------------------
# Stage data: fetch every bundled file (sources.tsv: URL, sha256, size), verify it, derive the
# tables and write MANIFEST.json. Downloads, the MSigDB archive among them, stay in this stage
# and are deleted in the same step; only the hallmark tables are written from the archive.
# ---------------------------------------------------------------------------------------------
FROM ghcr.io/magic-analytics/magic-py-gpu-base:1.1.0${MAGIC_BASE_DIGEST:+@}${MAGIC_BASE_DIGEST} AS data

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
COPY bundled_data/ /build/bundled_data/
COPY ATTRIBUTION.md /build/ATTRIBUTION.md
RUN set -eu; \
    umask 022; \
    /opt/conda/bin/python -I /build/bundled_data/build_data.py \
        /build/bundled_data/sources.tsv /build/downloads /build/data; \
    rm -rf /build/downloads; \
    cp /build/ATTRIBUTION.md /build/data/ATTRIBUTION.md; \
    chown -R root:root /build/data; \
    chmod -R a+rX,go-w /build/data

# ---------------------------------------------------------------------------------------------
# Final image.
# ---------------------------------------------------------------------------------------------
FROM ghcr.io/magic-analytics/magic-py-gpu-base:1.1.0${MAGIC_BASE_DIGEST:+@}${MAGIC_BASE_DIGEST}

ARG MAGIC_BASE_DIGEST
LABEL org.opencontainers.image.source="https://github.com/MaGIC-Analytics/MaGIC-Containers" \
      org.opencontainers.image.title="magic-py-sc-downstream" \
      org.opencontainers.image.version="1.0.0" \
      org.opencontainers.image.description="Single-cell downstream tier: decoupler, LIANA+, scVelo, CellRank, inferCNVpy, scirpy, Dandelion with IgBLAST, plotly and itables on magic-py-gpu-base 1.1.0, with a Jupyter kernel" \
      org.opencontainers.image.base.name="ghcr.io/magic-analytics/magic-py-gpu-base:1.1.0" \
      org.opencontainers.image.base.digest="${MAGIC_BASE_DIGEST}"

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# conda layer. /opt/magic/base-environment.lock.txt records the base's package lines as found
# in the base image. An added package may install a file that a base package owns: base_files.py
# puts every such file back and fails the build on any it could not. Only files this layer adds
# or changes get their ownership or mode fixed: a recursive chmod over /opt would copy every
# file of the base into this layer.
# The kernelspec is registered where the base registers its own (in the environment, found by
# Jupyter and Quarto through sys.prefix); the inherited magic-py-gpu-base kernelspec is removed.
RUN --mount=type=bind,source=environment.lock.txt,target=/mnt/magic-lock/environment.lock.txt \
    --mount=type=bind,source=base_files.py,target=/mnt/magic-lock/base_files.py \
    set -eu; \
    umask 022; \
    lock=/mnt/magic-lock/environment.lock.txt; \
    mkdir -p /opt/magic /build; \
    micromamba env export -p /opt/conda --explicit --md5 | grep -v '^[#@]' > /opt/magic/base-environment.lock.txt; \
    nbase=$(wc -l < /opt/magic/base-environment.lock.txt); \
    grep -v '^[#@]' "$lock" | sed -n "1,${nbase}p" | sort > /build/lock_head.txt; \
    sort /opt/magic/base-environment.lock.txt | cmp -s - /build/lock_head.txt \
        || { echo "the first $nbase package lines of environment.lock.txt differ from the base image" >&2; exit 1; }; \
    { echo '@EXPLICIT'; grep -v '^[#@]' "$lock" | tail -n +"$((nbase + 1))"; } > /build/added.txt; \
    echo "base package lines: $nbase; lines added: $(($(wc -l < /build/added.txt) - 1))"; \
    /opt/conda/bin/python -I /mnt/magic-lock/base_files.py save /build/base_files; \
    micromamba install -y -n base -f /build/added.txt; \
    micromamba clean -afy; \
    /opt/conda/bin/python -I /mnt/magic-lock/base_files.py restore /build/base_files; \
    micromamba env export -p /opt/conda --explicit --md5 | grep -v '^[#@]' | sort > /build/image.txt; \
    grep -v '^[#@]' "$lock" | sort | cmp -s - /build/image.txt \
        || { echo "installed packages differ from environment.lock.txt" >&2; diff <(grep -v '^[#@]' "$lock" | sort) /build/image.txt | head -n 20 >&2; exit 1; }; \
    /opt/conda/bin/python -m ipykernel install \
        --prefix /opt/conda \
        --name magic-py-sc-downstream \
        --display-name "MaGIC Python scRNA-seq downstream (magic-py-sc-downstream)"; \
    rm -rf /opt/conda/share/jupyter/kernels/magic-py-gpu-base; \
    rm -rf /build /opt/conda/pkgs /root/.cache /root/.local /home/mambauser/.cache /tmp/*; \
    find /opt -xdev ! -type l \( ! -user root -o ! -group root \) -exec chown -h root:root {} +; \
    find /opt -xdev ! -type l \( ! -perm -o+r -o -perm /022 -o \( -type d ! -perm -o+x \) \) -exec chmod a+rX,go-w {} +

# PyPI layer, every dependency from the conda layer. Wheels only, except the five pure-Python
# source archives that PyPI has no wheel for; those are built here without build isolation, so
# pip fetches no build tool. umask 022 makes the files pip writes world-readable and not
# world-writable; pip runs as root, so they are owned by root.
RUN --mount=type=bind,source=requirements.pip.lock.txt,target=/mnt/magic-lock/requirements.pip.lock.txt \
    set -eu; \
    umask 022; \
    PIP_NO_CACHE_DIR=1 /opt/conda/bin/python -m pip install --no-deps --require-hashes \
        --no-build-isolation --only-binary=:all: --no-binary=airr,changeo,presto,pyllist,distance \
        --no-input --disable-pip-version-check \
        -r /mnt/magic-lock/requirements.pip.lock.txt; \
    PIP_NO_CACHE_DIR=1 /opt/conda/bin/python -m pip check --disable-pip-version-check; \
    rm -rf /root/.cache /tmp/*

# Bundled reference tables, MANIFEST.json and ATTRIBUTION.md (root-owned, world-readable).
COPY --from=data /build/data /opt/magic/data

# ENV is inherited from the base unchanged (PATH, CONDA_PREFIX, PYTHONNOUSERSITE, the thread caps
# at 1, locale and time zone). The image sets no cache folder variable: callers export
# NUMBA_CACHE_DIR, MPLCONFIGDIR and CUPY_CACHE_DIR (README.md).
USER mambauser
WORKDIR /tmp
ENTRYPOINT []
CMD ["/bin/bash"]
