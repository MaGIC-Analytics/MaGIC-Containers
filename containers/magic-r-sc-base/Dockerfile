# magic-r-sc-base: R 4.5 single-cell base with anndataR (native .h5ad through rhdf5), IRkernel,
# knitr, rmarkdown, ggplot2 and standalone Quarto 1.11.9. No Python interpreter.
#
# R packages come from environment.lock.txt (explicit list: URL and md5 of every package), so the
# build runs no solver and CI publishes exactly the package set that was tested. Quarto is the
# standalone release (pinned by sha256), not the conda package: it carries its own deno, pandoc,
# dart-sass, esbuild and typst and finds them from its own location, so nothing depends on conda
# activation and no QUARTO_* variable is set. The image registers no kernelspec of its own and
# has no jupyter command: IRkernel is started directly from a connection file
# (R --slave -e "IRkernel::main()" --args <connection file>). See README.md.
#
# Build (host network: the default bridge has no DNS on the workstation):
#   docker build --network=host -t ghcr.io/magic-analytics/magic-r-sc-base:$(cat VERSION) .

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
      org.opencontainers.image.title="magic-r-sc-base" \
      org.opencontainers.image.version="1.0.0" \
      org.opencontainers.image.description="MaGIC R 4.5 single-cell base: anndataR and rhdf5 (native .h5ad), IRkernel, knitr, rmarkdown, ggplot2, standalone Quarto 1.11.9; no Python"

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# One explicit install from the lock file (bind-mounted, so it is in no layer), caches removed in
# the same layer, everything under /opt owned by root, world-readable and not world-writable.
# The install must not bring a Python interpreter or a jupyter command; the build stops if it
# does.
RUN --mount=type=bind,source=environment.lock.txt,target=/mnt/magic-lock/environment.lock.txt \
    set -eu; \
    micromamba install -y -n base -f /mnt/magic-lock/environment.lock.txt; \
    micromamba clean -afy; \
    rm -rf /opt/conda/pkgs /root/.cache /home/mambauser/.cache /tmp/* ; \
    if compgen -G '/opt/conda/bin/python*' >/dev/null || compgen -G '/opt/conda/bin/jupyter*' >/dev/null; then \
        echo "python or jupyter found under /opt/conda/bin" >&2; exit 1; \
    fi; \
    chown -R root:root /opt; \
    chmod -R a+rX,go-w /opt

# Font cache built at build time, so fontconfig never needs a writable cache directory at run
# time (otherwise every plot prints "Fontconfig error: No writable cache directories").
RUN set -eu; \
    /opt/conda/bin/fc-cache -f; \
    chown -R root:root /opt/conda/var/cache/fontconfig; \
    chmod -R a+rX,go-w /opt/conda/var/cache/fontconfig

COPY --from=quarto /opt/quarto /opt/quarto

# R_LIBS_USER, R_PROFILE_USER and R_ENVIRON_USER name paths that do not exist, so a library,
# .Rprofile or .Renviron under the user's home never leaks into the session. The thread
# variables keep BLAS and OpenMP to one thread unless the caller raises them.
ENV PATH=/opt/quarto/bin:/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    TZ=Etc/UTC \
    OMP_NUM_THREADS=1 \
    OPENBLAS_NUM_THREADS=1 \
    MKL_NUM_THREADS=1 \
    R_LIBS_USER=/.Rlibs \
    R_PROFILE_USER=/opt/magic/nonexistent/R_PROFILE_USER \
    R_ENVIRON_USER=/opt/magic/nonexistent/R_ENVIRON_USER

USER mambauser
WORKDIR /tmp
ENTRYPOINT []
CMD ["/bin/bash"]
