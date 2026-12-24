# cellranger: 10x Genomics Cell Ranger 11.0.0 with procps-ng, for local builds only.
#
# Cell Ranger may not be redistributed. This image is never built by CI and never pushed to any
# registry: it is built on a machine that holds the release archive, converted to a .sif and
# staged in the site's Apptainer image library (see README.md). The archive is not in this
# repository (.gitignore refuses *.tar.*); it is given to the build as a named build context, a
# folder that holds only `cellranger-11.0.0.tar.gz`, and read through a bind mount, so neither
# the archive nor a copy of it is in any layer.
#
# Build (host network: the conda packages of the lock are downloaded; the default bridge has no
# DNS on the workstation). <vendor dir> is a folder that holds only the release archive:
#   docker buildx build --builder default --network host \
#     --build-context vendor=<vendor dir> \
#     -t ghcr.io/magic-analytics/cellranger:$(cat VERSION) --load .
#
# Usage data: Cell Ranger collects and sends usage data by default. TENX_DISABLE_TELEMETRY is set
# in the image ENV (any non-empty value disables collection), together with the two switches
# that stop the upload and the configuration download on their own.

ARG BASE_IMAGE=mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198

# ---------------------------------------------------------------------------------------------
# Stage unpack: verify the archive against its sha256 and unpack it, without network. The tar
# members are world-writable and owned by the build user of 10x: ownership is not kept, the tree
# is given to root and made world-readable and not world-writable.
# ---------------------------------------------------------------------------------------------
FROM ${BASE_IMAGE} AS unpack

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ARG CELLRANGER_VERSION=11.0.0
ARG CELLRANGER_SHA256=94fc39930c11cd77a93d83a3f79865ef1290c8eeb623a715394b8ef1f060951a

RUN --network=none \
    --mount=type=bind,from=vendor,source=cellranger-11.0.0.tar.gz,target=/mnt/vendor/cellranger-11.0.0.tar.gz \
    set -eu; \
    echo "${CELLRANGER_SHA256}  /mnt/vendor/cellranger-${CELLRANGER_VERSION}.tar.gz" | sha256sum -c -; \
    mkdir -p /opt; \
    tar -xzf "/mnt/vendor/cellranger-${CELLRANGER_VERSION}.tar.gz" -C /opt --no-same-owner --no-same-permissions; \
    test -x "/opt/cellranger-${CELLRANGER_VERSION}/bin/cellranger"; \
    chown -R root:root "/opt/cellranger-${CELLRANGER_VERSION}"; \
    chmod -R a+rX,go-w "/opt/cellranger-${CELLRANGER_VERSION}"

# ---------------------------------------------------------------------------------------------
# Final image.
# ---------------------------------------------------------------------------------------------
FROM ${BASE_IMAGE}

# The software is under its vendor's licence, not under the base image's Apache-2.0, which the
# licences label would otherwise inherit.
LABEL org.opencontainers.image.source="https://github.com/MaGIC-Analytics/MaGIC-Containers" \
      org.opencontainers.image.title="cellranger" \
      org.opencontainers.image.version="11.0.0-1" \
      org.opencontainers.image.description="10x Genomics Cell Ranger 11.0.0 with procps-ng; local build only, not redistributable" \
      org.opencontainers.image.licenses="NOASSERTION"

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

COPY --from=unpack /opt/cellranger-11.0.0 /opt/cellranger-11.0.0

# Cell Ranger runs its own stages with the thread counts it reserves (--localcores) and sets the
# thread variables of each stage itself; the variables below hold for anything else run here.
ENV PATH=/opt/cellranger-11.0.0/bin:/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    TZ=Etc/UTC \
    OMP_NUM_THREADS=1 \
    OPENBLAS_NUM_THREADS=1 \
    MKL_NUM_THREADS=1 \
    TENX_DISABLE_TELEMETRY=1 \
    TENX_DISABLE_TELEMETRY_UPLOAD=1 \
    TENX_DISABLE_TELEMETRY_UPDATE=1

USER mambauser
WORKDIR /tmp
ENTRYPOINT []
CMD ["/bin/bash"]
