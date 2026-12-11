# magic-r-de: R 4.5 / Bioconductor 3.22 for TXIMPORT, DESEQ2 and DE_PLOTS.
#
# Packages come from environment.lock.txt (explicit list: URL and md5 of every package), so the
# build runs no solver and CI publishes exactly the package set that was tested. See README.md
# for the rebuild procedure.
#
# Build (host network: the default bridge has no DNS on the workstation):
#   docker build --network=host -t ghcr.io/magic-analytics/magic-r-de:$(cat VERSION) .

FROM mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198

LABEL org.opencontainers.image.source="https://github.com/MaGIC-Analytics/MaGIC-Containers" \
      org.opencontainers.image.title="magic-r-de" \
      org.opencontainers.image.version="1.0.1" \
      org.opencontainers.image.description="R 4.5 / Bioconductor 3.22: tximport, DESeq2, apeglm, ashr, limma, ComplexHeatmap and plotting packages"

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# One explicit install from the lock file (bind-mounted, so it is in no layer), caches removed in
# the same layer, everything under /opt owned by root, world-readable and not world-writable.
RUN --mount=type=bind,source=environment.lock.txt,target=/mnt/magic-lock/environment.lock.txt \
    set -eu; \
    micromamba install -y -n base -f /mnt/magic-lock/environment.lock.txt; \
    micromamba clean -afy; \
    rm -rf /opt/conda/pkgs /root/.cache /home/mambauser/.cache /tmp/* ; \
    chown -R root:root /opt; \
    chmod -R a+rX,go-w /opt

# Font cache built at build time, so fontconfig never needs a writable cache directory at run
# time (otherwise every plot prints "Fontconfig error: No writable cache directories").
RUN set -eu; \
    /opt/conda/bin/fc-cache -f; \
    chown -R root:root /opt/conda/var/cache/fontconfig; \
    chmod -R a+rX,go-w /opt/conda/var/cache/fontconfig

# Thread caps: BLAS (OpenBLAS, pthreads build) and OpenMP run single-threaded, so a task's
# parallelism is only what the module asks for (forked workers, nThreads) and multi-process
# R tasks do not oversubscribe shared nodes. How a host value interacts with them under
# Apptainer: README.md, "Environment contract".
ENV PATH=/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    TZ=Etc/UTC \
    R_LIBS_USER=/opt/magic/nonexistent/R_LIBS_USER \
    R_PROFILE_USER=/opt/magic/nonexistent/R_PROFILE_USER \
    R_ENVIRON_USER=/opt/magic/nonexistent/R_ENVIRON_USER \
    OMP_NUM_THREADS=1 \
    OPENBLAS_NUM_THREADS=1 \
    MKL_NUM_THREADS=1

USER mambauser
WORKDIR /tmp
ENTRYPOINT []
CMD ["/bin/bash"]
