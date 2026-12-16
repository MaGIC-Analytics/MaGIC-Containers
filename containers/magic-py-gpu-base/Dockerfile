# magic-py-gpu-base: Python 3.13 with CuPy and PyTorch on the CUDA 12.9 runtime, AnnData, a
# registered Jupyter kernel and standalone Quarto 1.11.9, for GPU analysis notebooks rendered
# with Quarto's Jupyter engine.
#
# Packages come from environment.lock.txt (explicit list: URL and md5 of every package), so the
# build runs no solver, needs no GPU and no CONDA_OVERRIDE_CUDA, and CI publishes exactly the
# package set that was tested. The CUDA runtime libraries are conda packages; only the NVIDIA
# driver comes from the host (docker --gpus, apptainer --nv). Quarto is the standalone release
# (pinned by sha256), not the conda package: it carries its own deno, pandoc, dart-sass, esbuild
# and typst and finds them from its own location, so no QUARTO_* variable is set. See README.md.
#
# Build (host network: the default bridge has no DNS on the workstation):
#   docker build --network=host -t ghcr.io/magic-analytics/magic-py-gpu-base:$(cat VERSION) .

# ---------------------------------------------------------------------------------------------
# Stage quarto: unpack the pinned standalone release (the tarball stays in this stage only).
# ---------------------------------------------------------------------------------------------
FROM mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198 AS quarto

USER root
ADD --checksum=sha256:9d037baa3b38ffac7217edca1d2e53760b0fab4d5749220740a32056e03a1530 \
    https://github.com/quarto-dev/quarto-cli/releases/download/v1.11.9/quarto-1.11.9-linux-amd64.tar.gz \
    /build/quarto.tar.gz
RUN set -eu; \
    mkdir -p /opt/quarto; \
    tar -xzf /build/quarto.tar.gz -C /opt/quarto --strip-components=1 --no-same-owner; \
    test -x /opt/quarto/bin/quarto; \
    chown -R root:root /opt/quarto; \
    chmod -R a+rX,go-w /opt/quarto

# ---------------------------------------------------------------------------------------------
# Final image.
# ---------------------------------------------------------------------------------------------
FROM mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198

LABEL org.opencontainers.image.source="https://github.com/MaGIC-Analytics/MaGIC-Containers" \
      org.opencontainers.image.title="magic-py-gpu-base" \
      org.opencontainers.image.version="1.0.0" \
      org.opencontainers.image.description="Python 3.13 with CuPy and PyTorch (CUDA 12.9), AnnData, a Jupyter kernel and standalone Quarto 1.11.9"

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# One explicit install from the lock file (bind-mounted, so it is in no layer), caches removed in
# the same layer. The Jupyter kernelspec is registered in the environment itself
# (/opt/conda/share/jupyter/kernels/), where Jupyter and Quarto find it through sys.prefix with
# no user directory; its argv names /opt/conda/bin/python by absolute path. The font cache is
# built here, so fontconfig never needs a writable cache directory at run time. Everything under
# /opt ends up owned by root, world-readable and not world-writable.
RUN --mount=type=bind,source=environment.lock.txt,target=/mnt/magic-lock/environment.lock.txt \
    set -eu; \
    micromamba install -y -n base -f /mnt/magic-lock/environment.lock.txt; \
    micromamba clean -afy; \
    /opt/conda/bin/python -m ipykernel install \
        --prefix /opt/conda \
        --name magic-py-gpu-base \
        --display-name "MaGIC Python GPU (magic-py-gpu-base)"; \
    /opt/conda/bin/fc-cache -f; \
    rm -rf /opt/conda/pkgs /root/.cache /root/.local /home/mambauser/.cache /tmp/* ; \
    chown -R root:root /opt; \
    chmod -R a+rX,go-w /opt

COPY --from=quarto /opt/quarto /opt/quarto

# CONDA_PREFIX: CuPy compiles kernels at run time with NVRTC and must find the CUDA headers
# installed by conda (from cuda-cudart-dev and cuda-cccl, under
# /opt/conda/targets/x86_64-linux/include). It looks them up through cuda-pathfinder, whose
# conda search step reads CONDA_PREFIX; without it every kernel compilation fails with "Failed
# to find CUDA headers". Only `conda activate` would set it, and nothing is activated here (an
# environment cleaned by the container runtime, such as apptainer --cleanenv, keeps only the
# image's ENV), so the image sets it.
# PYTHONNOUSERSITE: keeps ~/.local/lib/python3.13/site-packages off sys.path, so packages in a
# bind-mounted home directory never shadow or extend the pinned environment.
# The three *_NUM_THREADS variables make BLAS, OpenMP and PyTorch start single-threaded; a
# caller that has reserved more cores raises them explicitly.
ENV PATH=/opt/quarto/bin:/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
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
