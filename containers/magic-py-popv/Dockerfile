# magic-py-popv: popV 0.6.1 (cell-type annotation from pretrained reference models) on Python
# 3.12, with the CPU-only TensorFlow 2.17 (for OnClass) and PyTorch 2.14.1 built for CUDA 12.9
# (for scVI and scANVI). A tool image: no Jupyter kernel, no Quarto, and no model or ontology
# file; those are staged outside the image and given to popV by path.
#
# conda packages come from environment.lock.txt (explicit list: URL and md5 of every package), so
# the build runs no solver and needs no GPU. The PyPI-only packages come from
# requirements.pip.lock.txt: wheels only, hash-pinned, installed with --no-deps, every
# dependency coming from the conda layer. The build fails unless the installed conda packages
# equal the lock, the pip-installed distributions equal the pip lock, and `pip check` reports
# nothing but the one mapped line (tests/pip_check_filtered.py). See README.md.
#
# Build (host network: the default bridge has no DNS on the workstation):
#   docker build --network=host -t ghcr.io/magic-analytics/magic-py-popv:$(cat VERSION) .

FROM mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198

LABEL org.opencontainers.image.source="https://github.com/MaGIC-Analytics/MaGIC-Containers" \
      org.opencontainers.image.title="magic-py-popv" \
      org.opencontainers.image.version="1.0.0" \
      org.opencontainers.image.description="popV 0.6.1 with CPU TensorFlow 2.17 and PyTorch 2.14.1 (CUDA 12.9) on Python 3.12; no model or ontology inside"

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# Package downloads (about 4.3 GB, several archives above 300 MB): two parallel transfers and
# more retries, so a throttled or stalling link does not abort the install. Build arguments
# reach the RUN step below as environment variables and are not part of the image's
# environment; they change how packages are fetched, never which.
ARG MAMBA_DOWNLOAD_THREADS=2
ARG MAMBA_REMOTE_MAX_RETRIES=8

# conda layer: one explicit install from the lock file (bind-mounted, so it is in no layer),
# caches removed in the same layer. The font cache is built here, so fontconfig never needs a
# writable cache directory at run time. Everything under /opt ends up owned by root,
# world-readable and not world-writable.
RUN --mount=type=bind,source=environment.lock.txt,target=/mnt/magic-lock/environment.lock.txt \
    set -eu; \
    lock=/mnt/magic-lock/environment.lock.txt; \
    micromamba install -y -n base -f "$lock"; \
    micromamba clean -afy; \
    micromamba env export -p /opt/conda --explicit --md5 | grep -v '^[#@]' | sort > /root/image.txt; \
    grep -v '^[#@]' "$lock" | sort | cmp -s - /root/image.txt \
        || { echo "installed packages differ from environment.lock.txt" >&2; diff <(grep -v '^[#@]' "$lock" | sort) /root/image.txt | head -n 20 >&2; exit 1; }; \
    /opt/conda/bin/fc-cache -f; \
    rm -rf /root/image.txt /opt/conda/pkgs /root/.cache /root/.local /home/mambauser/.cache /tmp/* ; \
    chown -R root:root /opt; \
    chmod -R a+rX,go-w /opt

# PyPI layer: wheels only (--only-binary), so pip builds nothing and fetches no build tool.
# tensorflow-cpu is TensorFlow's CPU-only wheel; popV declares the requirement under the name
# `tensorflow`, the one line the filtered `pip check` accepts. umask 022 makes the files pip
# writes world-readable and not world-writable; pip runs as root, so they are owned by root.
RUN --mount=type=bind,source=requirements.pip.lock.txt,target=/mnt/magic-lock/requirements.pip.lock.txt \
    --mount=type=bind,source=tests/pip_check_filtered.py,target=/mnt/magic-lock/pip_check_filtered.py \
    set -eu; \
    umask 022; \
    PIP_NO_CACHE_DIR=1 /opt/conda/bin/python -m pip install --no-deps --require-hashes \
        --only-binary=:all: --no-input --disable-pip-version-check \
        -r /mnt/magic-lock/requirements.pip.lock.txt; \
    /opt/conda/bin/python -I /mnt/magic-lock/pip_check_filtered.py /mnt/magic-lock/requirements.pip.lock.txt; \
    rm -rf /root/.cache /tmp/*

# CONDA_PREFIX: nothing activates the environment (apptainer --cleanenv keeps only the image's
# ENV), so tools that locate the environment through it find /opt/conda.
# PYTHONNOUSERSITE: packages under ~/.local in a bind-mounted home never shadow the pinned ones.
# The three *_NUM_THREADS variables make BLAS, OpenMP and PyTorch start single-threaded; a caller
# that has reserved more cores raises them.
# The image sets no cache or configuration folder variable: callers export them (README.md).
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
