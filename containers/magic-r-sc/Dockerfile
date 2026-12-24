# magic-r-sc: R 4.5 / Bioconductor 3.22 single-cell tier. Doublets (scDblFinder), ambient RNA
# (SoupX, celda/DecontX), ADT normalisation (dsb), annotation (SingleR, celldex mapping tables),
# reference transfer and opt-in RPCA integration (Seurat 5 with BPCells), composition (sccomp with
# precompiled Stan models, speckle/propeller), trajectories (monocle3, slingshot), .h5ad input and
# output (anndataR), and the notebook tier: IRkernel, knitr, rmarkdown, plotly, DT and standalone
# Quarto 1.11.9.
#
# Conda packages come from environment.lock.txt (explicit list: URL and md5 of every package), so
# the build runs no solver and CI publishes exactly the package set that was tested. dsb has no
# conda build for R 4.5 and comes from its CRAN source release, pinned by sha256. Quarto is the
# standalone release (pinned by sha256), not the conda package. The image registers no kernelspec
# of its own and has no jupyter command: IRkernel is started directly from a connection file
# (R --slave -e "IRkernel::main()" --args <connection file>). See README.md.
#
# Build (host network: the default bridge has no DNS on the workstation):
#   docker build --network=host -t ghcr.io/magic-analytics/magic-r-sc:$(cat VERSION) .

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
# Stage env: packages from the lock file, dsb, the compiled sccomp models.
# ---------------------------------------------------------------------------------------------
FROM mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198 AS env

LABEL org.opencontainers.image.source="https://github.com/MaGIC-Analytics/MaGIC-Containers" \
      org.opencontainers.image.title="magic-r-sc" \
      org.opencontainers.image.version="1.0.0" \
      org.opencontainers.image.description="MaGIC R 4.5 / Bioconductor 3.22 single-cell tier: scDblFinder, SoupX, celda, dsb, SingleR, celldex, Seurat 5 with BPCells, sccomp with precompiled Stan models, speckle, monocle3, slingshot, anndataR; IRkernel, knitr, rmarkdown, plotly, DT and standalone Quarto 1.11.9"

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

# dsb 2.0.1 (pure R, no compiled code) from its CRAN source release. CRAN serves the current
# release under src/contrib/ and moves it to src/contrib/Archive/dsb/ when a newer one appears;
# whichever answers must match the same sha256.
ARG DSB_VERSION=2.0.1
ARG DSB_SHA256=305d5c30b5360182337d67e3f6cbc17271b85afe38d1e10771cca77d5f9402e8
RUN set -eu; \
    export PATH=/opt/conda/bin:$PATH; \
    d="$(mktemp -d)"; f="$d/dsb_${DSB_VERSION}.tar.gz"; got=""; \
    for u in "https://cran.r-project.org/src/contrib/dsb_${DSB_VERSION}.tar.gz" \
             "https://cran.r-project.org/src/contrib/Archive/dsb/dsb_${DSB_VERSION}.tar.gz"; do \
        if curl -fsSL --retry 3 -o "$f" "$u" && echo "${DSB_SHA256}  $f" | sha256sum -c -; then got="$u"; break; fi; \
        rm -f "$f"; \
    done; \
    [[ -n "$got" ]] || { echo "dsb ${DSB_VERSION}: no source matched sha256 ${DSB_SHA256}" >&2; exit 1; }; \
    echo "dsb ${DSB_VERSION} from $got"; \
    R CMD INSTALL --no-test-load -l /opt/conda/lib/R/library "$f"; \
    Rscript -e 'library(dsb); cat("dsb", format(packageVersion("dsb")), "installed\n")'; \
    rm -rf "$d" /tmp/* /root/.cache; \
    chown -R root:root /opt/conda/lib/R/library/dsb; \
    chmod -R a+rX,go-w /opt/conda/lib/R/library/dsb

# sccomp Stan models, compiled once here with portable flags (x86-64-v3: AVX2 and FMA, never
# -march=native), into the sccomp package folder (executables) and /opt/magic/stan_models (the
# model objects sccomp loads when called with cache_stan_model = "/opt/magic/stan_models").
# The compilers are named by full path because conda activation is never run. The build log
# shows make/local, every compiler command line and the vector instructions in the executables.
RUN --mount=type=bind,source=stan/compile_sccomp_models.R,target=/mnt/magic-build/compile_sccomp_models.R \
    set -eu; \
    export PATH=/opt/conda/bin:$PATH CMDSTAN=/opt/conda/bin/cmdstan HOME=/root; \
    touch /tmp/magic-build-start; sleep 1; \
    printf '%s\n' \
        'CXX=/opt/conda/bin/x86_64-conda-linux-gnu-c++' \
        'CC=/opt/conda/bin/x86_64-conda-linux-gnu-gcc' \
        'CXXFLAGS += -march=x86-64-v3 -mtune=generic' >>"$CMDSTAN/make/local"; \
    echo "== $CMDSTAN/make/local"; cat "$CMDSTAN/make/local"; \
    if grep -qE 'native' "$CMDSTAN/make/local"; then echo "make/local names a native CPU target" >&2; exit 1; fi; \
    rm -f "$CMDSTAN"/src/cmdstan/main_threads.o "$CMDSTAN"/src/cmdstan/main_threads.d; \
    mkdir -p /opt/magic/stan_models; \
    Rscript /mnt/magic-build/compile_sccomp_models.R /opt/magic/stan_models; \
    echo "== vector instructions in the compiled models (objdump)"; \
    for exe in /opt/conda/lib/R/library/sccomp/stan/glm_multi_beta_binomial*; do \
        [[ -x "$exe" && "$exe" != *.stan ]] || continue; \
        dis="$(x86_64-conda-linux-gnu-objdump -d --no-show-raw-insn "$exe")"; \
        ymm="$(grep -c '%ymm' <<<"$dis" || true)"; fma="$(grep -c 'vfmadd' <<<"$dis" || true)"; \
        zmm="$(grep -c '%zmm' <<<"$dis" || true)"; \
        echo "$(basename "$exe"): ymm operands $ymm, vfmadd $fma, zmm operands $zmm"; \
        [[ "$zmm" -eq 0 ]] || { echo "AVX-512 instructions in $exe" >&2; exit 1; }; \
    done; \
    find /opt -xdev -newer /tmp/magic-build-start \( -type f -o -type d \) \
        -exec chown root:root {} + -exec chmod a+rX,go-w {} +; \
    rm -rf /tmp/* /root/.cache /root/.cmdstan*

# Font cache built at build time, so fontconfig never needs a writable cache directory at run
# time (otherwise every plot prints "Fontconfig error: No writable cache directories").
RUN set -eu; \
    /opt/conda/bin/fc-cache -f; \
    chown -R root:root /opt/conda/var/cache/fontconfig; \
    chmod -R a+rX,go-w /opt/conda/var/cache/fontconfig

COPY --chown=root:root --chmod=0755 bin/magic-write-celldex-refs.R /opt/magic/bin/

# ---------------------------------------------------------------------------------------------
# Stage data: this image bundles no reference data. The celldex references are written as .rds
# files outside the image (bin/magic-write-celldex-refs.R, on a machine with network) and staged
# on shared storage; /opt/magic/data stays empty.
# ---------------------------------------------------------------------------------------------
FROM env AS data
RUN mkdir -p /opt/magic/data && chown root:root /opt/magic/data && chmod 0755 /opt/magic/data

# ---------------------------------------------------------------------------------------------
# Final image: env plus /opt/magic/data and /opt/quarto.
# ---------------------------------------------------------------------------------------------
FROM env

COPY --from=data /opt/magic/data /opt/magic/data
COPY --from=quarto /opt/quarto /opt/quarto

# R_LIBS_USER, R_PROFILE_USER and R_ENVIRON_USER name paths that do not exist, so a library,
# .Rprofile or .Renviron under the user's home never leaks into the session. The thread
# variables keep BLAS and OpenMP to one thread unless the caller raises them. CMDSTAN is what
# conda activation would set (cmdstanr needs it even to run a compiled model);
# MAGIC_STAN_MODELS is the model cache that every sccomp call must name. GDAL_DATA,
# GDAL_DRIVER_PATH, PROJ_DATA and UDUNITS2_XML_PATH are what the GDAL, PROJ and udunits
# activation scripts would set (sf, terra and units, through monocle3).
ENV PATH=/opt/quarto/bin:/opt/magic/bin:/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    TZ=Etc/UTC \
    OMP_NUM_THREADS=1 \
    OPENBLAS_NUM_THREADS=1 \
    MKL_NUM_THREADS=1 \
    R_LIBS_USER=/.Rlibs \
    R_PROFILE_USER=/opt/magic/nonexistent/R_PROFILE_USER \
    R_ENVIRON_USER=/opt/magic/nonexistent/R_ENVIRON_USER \
    CMDSTAN=/opt/conda/bin/cmdstan \
    MAGIC_STAN_MODELS=/opt/magic/stan_models \
    GDAL_DATA=/opt/conda/share/gdal \
    GDAL_DRIVER_PATH=/opt/conda/lib/gdalplugins \
    PROJ_DATA=/opt/conda/share/proj \
    UDUNITS2_XML_PATH=/opt/conda/share/udunits/udunits2.xml

RUN set -eu; \
    for p in "$CMDSTAN/bin/stanc" "$GDAL_DATA" "$PROJ_DATA/proj.db" "$UDUNITS2_XML_PATH"; do \
        test -e "$p" || { echo "missing: $p" >&2; exit 1; }; \
    done; \
    test -z "$(ls -A /opt/magic/data)"

USER mambauser
WORKDIR /tmp
ENTRYPOINT []
CMD ["/bin/bash"]
