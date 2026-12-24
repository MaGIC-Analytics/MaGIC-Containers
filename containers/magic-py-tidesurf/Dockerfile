# magic-py-tidesurf: tidesurf 0.4.0 (spliced and unspliced counts from 10x Genomics BAM files)
# with pysam, on Python 3.13. A tool image: no Jupyter kernel, no Quarto.
#
# conda packages come from environment.lock.txt (explicit list: URL and md5 of every package), so
# the build runs no solver. tidesurf exists only on PyPI: it is installed from
# requirements.pip.lock.txt, hash-pinned, with --no-deps (every dependency comes from the conda
# lock), binary wheels only, and the build fails unless `pip check` passes. See README.md.
#
# Build (host network: the default bridge has no DNS on the workstation):
#   docker build --network=host -t ghcr.io/magic-analytics/magic-py-tidesurf:$(cat VERSION) .

FROM mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198

LABEL org.opencontainers.image.source="https://github.com/MaGIC-Analytics/MaGIC-Containers" \
      org.opencontainers.image.title="magic-py-tidesurf" \
      org.opencontainers.image.version="1.0.0" \
      org.opencontainers.image.description="tidesurf 0.4.0 with pysam 0.24.1 on Python 3.13"

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# One explicit install from the lock file (bind-mounted, so it is in no layer), caches removed in
# the same layer, everything under /opt owned by root, world-readable and not world-writable.
RUN --mount=type=bind,source=environment.lock.txt,target=/mnt/magic-lock/environment.lock.txt \
    set -eu; \
    micromamba install -y -n base -f /mnt/magic-lock/environment.lock.txt; \
    micromamba clean -afy; \
    rm -rf /opt/conda/pkgs /root/.cache /root/.local /home/mambauser/.cache /tmp/* ; \
    chown -R root:root /opt; \
    chmod -R a+rX,go-w /opt

# The PyPI part, in its own layer. umask 022 makes the files pip writes world-readable and not
# world-writable without a chmod over /opt (which would copy the whole environment into this
# layer); pip runs as root, so they are owned by root.
# tidesurf is licensed GPL-3.0-only. Its wheel ships the full licence text in its dist-info
# (licenses/LICENSE, listed with its hash in the wheel's RECORD); a copy also goes to
# /opt/magic/LICENSES/, where the image keeps the licences of what it redistributes.
RUN --mount=type=bind,source=requirements.pip.lock.txt,target=/mnt/magic-lock/requirements.pip.lock.txt \
    set -eu; \
    umask 022; \
    PIP_NO_CACHE_DIR=1 /opt/conda/bin/python -m pip install --no-deps --require-hashes \
        --only-binary=:all: --no-input --disable-pip-version-check \
        -r /mnt/magic-lock/requirements.pip.lock.txt; \
    PIP_NO_CACHE_DIR=1 /opt/conda/bin/python -m pip check --disable-pip-version-check; \
    licence=/opt/conda/lib/python3.13/site-packages/tidesurf-0.4.0.dist-info/licenses/LICENSE; \
    test -s "$licence"; \
    mkdir -p /opt/magic/LICENSES; \
    cp "$licence" /opt/magic/LICENSES/tidesurf-0.4.0.GPL-3.0.txt; \
    rm -rf /root/.cache /tmp/*

# CONDA_PREFIX: nothing activates the environment (apptainer --cleanenv keeps only the image's
# ENV), so tools that locate the environment through it find /opt/conda.
# PYTHONNOUSERSITE: packages under ~/.local in a bind-mounted home never shadow the pinned ones.
# The three *_NUM_THREADS variables make BLAS and OpenMP start single-threaded.
ENV PATH=/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    TZ=Etc/UTC \
    OMP_NUM_THREADS=1 \
    OPENBLAS_NUM_THREADS=1 \
    MKL_NUM_THREADS=1 \
    CONDA_PREFIX=/opt/conda \
    PYTHONNOUSERSITE=1

USER mambauser
WORKDIR /tmp
ENTRYPOINT []
CMD ["/bin/bash"]
