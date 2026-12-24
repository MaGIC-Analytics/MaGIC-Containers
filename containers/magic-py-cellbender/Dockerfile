# magic-py-cellbender: CellBender 0.4.0 (remove-background) with PyTorch 2.14.1 built for CUDA
# 12.9, on Python 3.13. A tool image: no Jupyter kernel of its own and no Quarto.
#
# Packages come from environment.lock.txt (explicit list: URL and md5 of every package), so the
# build runs no solver, needs no GPU and no CONDA_OVERRIDE_CUDA, and CI publishes exactly the
# package set that was tested. The CUDA runtime libraries are conda packages; only the NVIDIA
# driver comes from the host (docker --gpus, apptainer --nv). See README.md.
#
# Build (host network: the default bridge has no DNS on the workstation):
#   docker build --network=host -t ghcr.io/magic-analytics/magic-py-cellbender:$(cat VERSION) .

FROM mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198

LABEL org.opencontainers.image.source="https://github.com/MaGIC-Analytics/MaGIC-Containers" \
      org.opencontainers.image.title="magic-py-cellbender" \
      org.opencontainers.image.version="1.0.0" \
      org.opencontainers.image.description="CellBender 0.4.0 with PyTorch 2.14.1 (CUDA 12.9) on Python 3.13"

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

# CONDA_PREFIX: nothing activates the environment (apptainer --cleanenv keeps only the image's
# ENV), so tools that locate the environment through it find /opt/conda.
# PYTHONNOUSERSITE: packages under ~/.local in a bind-mounted home never shadow the pinned ones.
# The three *_NUM_THREADS variables make BLAS, OpenMP and PyTorch start single-threaded; a caller
# that has reserved more cores raises them (CellBender's --cpu-threads sets PyTorch's pool).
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
