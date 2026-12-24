# split-pipe: the Parse Biosciences pipeline split-pipe 1.9.0 with STAR, samtools, htslib, pigz
# and procps-ng, for local builds only.
#
# split-pipe may not be redistributed. This image is never built by CI and never pushed to any
# registry: it is built on a machine that holds the release archive, converted to a .sif and
# staged in the site's Apptainer image library (see README.md). The archive is not in this
# repository (.gitignore refuses *.zip); it is given to the build as a named build context, a
# folder that holds only `ParseBiosciences-Pipeline.1.9.0.zip`, and read through a bind mount in
# the build stage, so neither the archive nor the wheel built from it is in any layer.
#
# Build (host network: the conda packages of both locks are downloaded; the default bridge has
# no DNS on the workstation). <vendor dir> is a folder that holds only the release archive:
#   docker buildx build --builder default --network host \
#     --build-context vendor=<vendor dir> \
#     -t ghcr.io/magic-analytics/split-pipe:$(cat VERSION) --load .
#
# Every step that reads the release archive or code built from it runs without network
# (RUN --network=none). split-pipe sends no usage data (it has no network code).

ARG BASE_IMAGE=mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198

# ---------------------------------------------------------------------------------------------
# Stage build: verify the archive against its sha256, unpack it and build a wheel of split-pipe
# (three Cython extensions) with the pinned build environment, without network and without
# installing any dependency. The release's licence agreement is set aside, under its own file
# name, for the final image.
# ---------------------------------------------------------------------------------------------
FROM ${BASE_IMAGE} AS build

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

RUN --mount=type=bind,source=environment.build.lock.txt,target=/mnt/magic-lock/environment.build.lock.txt \
    set -eu; \
    micromamba install -y -n base -f /mnt/magic-lock/environment.build.lock.txt; \
    micromamba clean -afy

ARG SPLITPIPE_VERSION=1.9.0
ARG SPLITPIPE_SHA256=3315f6fda8216d8ba9d2c7615c94adea5350a7bd8925ba5912709ebadb91ed8b

RUN --network=none \
    --mount=type=bind,from=vendor,source=ParseBiosciences-Pipeline.1.9.0.zip,target=/mnt/vendor/ParseBiosciences-Pipeline.1.9.0.zip \
    set -eu; \
    export PATH="/opt/conda/bin:${PATH}"; \
    archive="/mnt/vendor/ParseBiosciences-Pipeline.${SPLITPIPE_VERSION}.zip"; \
    echo "${SPLITPIPE_SHA256}  ${archive}" | sha256sum -c -; \
    mkdir -p /build/src /build/wheels /build/licence; \
    /opt/conda/bin/python -I -m zipfile -e "${archive}" /build/src; \
    cd "/build/src/ParseBiosciences-Pipeline.${SPLITPIPE_VERSION}"; \
    PIP_NO_INDEX=1 /opt/conda/bin/python -m pip wheel . \
        --no-deps --no-build-isolation --no-index --no-cache-dir -w /build/wheels; \
    ls -l /build/wheels; \
    test -f "/build/wheels/splitpipe-${SPLITPIPE_VERSION}-cp312-cp312-linux_x86_64.whl"; \
    cp Parse_Biosciences_Software_License_Agreement_v1.4.pdf /build/licence/; \
    chmod 0755 /build/licence; \
    chmod 0644 /build/licence/Parse_Biosciences_Software_License_Agreement_v1.4.pdf

# ---------------------------------------------------------------------------------------------
# Final image.
# ---------------------------------------------------------------------------------------------
FROM ${BASE_IMAGE}

# The software is under its vendor's licence, not under the base image's Apache-2.0, which the
# licences label would otherwise inherit.
LABEL org.opencontainers.image.source="https://github.com/MaGIC-Analytics/MaGIC-Containers" \
      org.opencontainers.image.title="split-pipe" \
      org.opencontainers.image.version="1.9.0-1" \
      org.opencontainers.image.description="Parse Biosciences split-pipe 1.9.0 with STAR, samtools and pigz; local build only, not redistributable" \
      org.opencontainers.image.licenses="NOASSERTION"

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# One explicit install from the lock file (bind-mounted, so it is in no layer), caches removed in
# the same layer. The font cache of fontconfig is built here, so it never needs a writable cache
# directory at run time. Everything under /opt is owned by root, world-readable and not
# world-writable (set in this layer, so the files are not copied into a second one).
RUN --mount=type=bind,source=environment.lock.txt,target=/mnt/magic-lock/environment.lock.txt \
    set -eu; \
    micromamba install -y -n base -f /mnt/magic-lock/environment.lock.txt; \
    micromamba clean -afy; \
    /opt/conda/bin/fc-cache -f; \
    rm -rf /opt/conda/pkgs /root/.cache /home/mambauser/.cache /tmp/*; \
    chown -R root:root /opt; \
    chmod -R a+rX,go-w /opt

# split-pipe from the wheel of the build stage (bind-mounted, so it is in no layer), with no
# dependency and no index: the lock supplies every dependency, which pip check confirms. The one
# line pip check is allowed to print is the requirement "python-igraph": the conda-forge package
# python-igraph installs the same module (igraph) under its current distribution name, igraph,
# so the requirement is met by name change only. The files pip adds get the ownership and modes
# of the rest of /opt.
RUN --network=none \
    --mount=type=bind,from=build,source=/build/wheels,target=/mnt/wheels \
    set -eu; \
    /opt/conda/bin/python -m pip install --no-deps --no-index --no-cache-dir \
        /mnt/wheels/splitpipe-1.9.0-cp312-cp312-linux_x86_64.whl; \
    /opt/conda/bin/python -I -c 'import importlib.metadata as m, igraph; assert m.version("igraph") == igraph.__version__ == "1.0.0", igraph.__version__'; \
    check="$(/opt/conda/bin/python -m pip check 2>&1 || true)"; \
    printf '%s\n' "$check"; \
    test "$check" = "splitpipe 1.9.0 requires python-igraph, which is not installed."; \
    rm -rf /root/.cache /root/.local /tmp/*; \
    added=(/opt/conda/bin/split-pipe /opt/conda/lib/python3.12/site-packages/splitpipe \
           /opt/conda/lib/python3.12/site-packages/splitpipe-1.9.0.dist-info); \
    chown -R root:root "${added[@]}"; \
    chmod -R a+rX,go-w "${added[@]}"

# The vendor's licence agreement, as shipped in the release (owned by root, world-readable).
COPY --from=build /build/licence/ /opt/split-pipe/LICENSE/

# PYTHONNOUSERSITE: keeps ~/.local/lib/python3.12/site-packages off sys.path, so packages in a
# bind-mounted home directory never shadow or extend the pinned environment.
# The three *_NUM_THREADS variables make BLAS and OpenMP start single-threaded; split-pipe takes
# its own thread count from --nthreads (without it, from the host's CPU count).
ENV PATH=/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    TZ=Etc/UTC \
    OMP_NUM_THREADS=1 \
    OPENBLAS_NUM_THREADS=1 \
    MKL_NUM_THREADS=1 \
    PYTHONNOUSERSITE=1

USER mambauser
WORKDIR /tmp
ENTRYPOINT []
CMD ["/bin/bash"]
