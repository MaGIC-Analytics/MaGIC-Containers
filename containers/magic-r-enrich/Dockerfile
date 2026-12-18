# magic-r-enrich: R 4.5 / Bioconductor 3.22 for PATHWAY, GSVA, WGCNA and STRING_PPI, with the
# bundled MSigDB gene-set tables and STRING v12.0 tables under /opt/magic/data (MAGIC_DATA_DIR),
# and the notebook tier of those steps: IRkernel, knitr, rmarkdown, the plotly and DT htmlwidgets
# and standalone Quarto 1.11.9.
#
# Packages come from environment.lock.txt (explicit list: URL and md5 of every package), so the
# build runs no solver and CI publishes exactly the package set that was tested.
# Quarto is the standalone release (pinned by sha256), not the conda package; it finds its
# bundled tools from its own location, so no QUARTO_* variable is set. The image registers no
# kernelspec of its own and has no jupyter command: IRkernel is started directly from a
# connection file (R --slave -e "IRkernel::main()" --args <connection file>).
# The bundled tables are built in the separate `data` stage; only /opt/magic/data is copied into
# the final image, so the raw STRING downloads and the msigdbr cache (which still holds the
# stripped KEGG_LEGACY and BioCarta sets) are in no layer of the published image.
# See README.md and ATTRIBUTION.md.
#
# Build (host network: the default bridge has no DNS on the workstation):
#   docker build --network=host -t ghcr.io/magic-analytics/magic-r-enrich:$(cat VERSION) .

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
# Stage env: packages from the lock file, the two export helpers on PATH.
# ---------------------------------------------------------------------------------------------
FROM mambaorg/micromamba:2.10.0-debian13-slim@sha256:e1476182cd40eb1f7c0cfae4adec9bfd78f3d7f05c61368306abfdc8939c1198 AS env

LABEL org.opencontainers.image.source="https://github.com/MaGIC-Analytics/MaGIC-Containers" \
      org.opencontainers.image.title="magic-r-enrich" \
      org.opencontainers.image.version="1.0.2" \
      org.opencontainers.image.description="MaGIC R 4.5 / Bioconductor 3.22 enrichment: fgsea, clusterProfiler, enrichplot, GSVA, WGCNA, igraph, ggraph; bundled MSigDB 2026.1 gene sets and STRING v12.0 tables; notebook tier with IRkernel, knitr, rmarkdown, plotly, DT and standalone Quarto 1.11.9"

USER root
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# One explicit install from the lock file (bind-mounted, so it is in no layer), caches removed in
# the same layer, everything under /opt owned by root, world-readable and not world-writable.
# bioconductor-go.db fetches its data in a post-link script, hence the network during this step.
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

COPY --chown=root:root --chmod=0755 bin/magic-export-genesets.R bin/magic-export-string.R /opt/magic/bin/

# Thread caps: BLAS (OpenBLAS, pthreads build) and OpenMP run single-threaded, so a task's
# parallelism is only what the module asks for (forked workers, nThreads) and multi-process
# R tasks do not oversubscribe shared nodes. How a host value interacts with them under
# Apptainer: README.md, "Environment contract".
ENV PATH=/opt/quarto/bin:/opt/magic/bin:/opt/conda/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    TZ=Etc/UTC \
    R_LIBS_USER=/opt/magic/nonexistent/R_LIBS_USER \
    R_PROFILE_USER=/opt/magic/nonexistent/R_PROFILE_USER \
    R_ENVIRON_USER=/opt/magic/nonexistent/R_ENVIRON_USER \
    OMP_NUM_THREADS=1 \
    OPENBLAS_NUM_THREADS=1 \
    MKL_NUM_THREADS=1 \
    MAGIC_DATA_DIR=/opt/magic/data

# ---------------------------------------------------------------------------------------------
# Stage data: pinned downloads (sha256 checked by ADD), export with the network switched off.
# ---------------------------------------------------------------------------------------------
FROM env AS data

ARG MSIGDB_ZIP_MD5=512ba99c6827141a9d471972b812d4ac

# msigdbr 26.1.1 data release (Zenodo record 18968178).
ADD --checksum=sha256:84c8ff3270db946ced2a7a4beacf866a3d4ce138af2cbdb1dae76eacb4d4c576 \
    "https://zenodo.org/records/18968178/files/msigdb.2026.1.zip?download=1" /build/src/msigdb.2026.1.zip

# STRING v12.0, human (9606) and mouse (10090).
ADD --checksum=sha256:3e22f32572211aa341d5b4bd08d30c32e693e294603202120936872f87719d4f \
    https://stringdb-downloads.org/download/protein.links.v12.0/9606.protein.links.v12.0.txt.gz /build/src/string/
ADD --checksum=sha256:144de4b0d98c6a7dfde6ddc2591cf88657f27b989eadff4f501450c3ed1f0f1c \
    https://stringdb-downloads.org/download/protein.info.v12.0/9606.protein.info.v12.0.txt.gz /build/src/string/
ADD --checksum=sha256:b65f730b993ed0c1bd72edf4565d3d425db42861101b29699704810e8f125680 \
    https://stringdb-downloads.org/download/protein.aliases.v12.0/9606.protein.aliases.v12.0.txt.gz /build/src/string/
ADD --checksum=sha256:803775e1d1a47864561e41944bf1f988094a836991e7cf13e4229233fc8cff3d \
    https://stringdb-downloads.org/download/protein.links.v12.0/10090.protein.links.v12.0.txt.gz /build/src/string/
ADD --checksum=sha256:ededc5cefddea16013c4d8f7d5a1080efea22d4b3f1f090c27019eb1d5209c08 \
    https://stringdb-downloads.org/download/protein.info.v12.0/10090.protein.info.v12.0.txt.gz /build/src/string/
ADD --checksum=sha256:2f1ccd371548d9db5784d341984209431a26573c3b34f16161bfe9052168159c \
    https://stringdb-downloads.org/download/protein.aliases.v12.0/10090.protein.aliases.v12.0.txt.gz /build/src/string/

# Gene sets. The pinned zip is placed in the msigdbr cache and unzipped there (msigdbr 26.1.1
# only extracts right after its own download). No network: msigdbr must use the pinned file.
RUN --network=none \
    set -eu; \
    echo "${MSIGDB_ZIP_MD5}  /build/src/msigdb.2026.1.zip" | md5sum -c -; \
    mkdir -p /build/cache/R/msigdbr /opt/magic/data/msigdb; \
    cp /build/src/msigdb.2026.1.zip /build/cache/R/msigdbr/; \
    Rscript -e 'utils::unzip("/build/cache/R/msigdbr/msigdb.2026.1.zip", exdir = "/build/cache/R/msigdbr")'; \
    for sp in human:"Homo sapiens" mouse:"Mus musculus"; do \
        magic-export-genesets.R --species "${sp#*:}" --outdir "/opt/magic/data/msigdb/${sp%%:*}" \
            --cache_dir /build/cache --manifest /opt/magic/data/msigdb/MANIFEST.json; \
    done; \
    for sp in human mouse; do \
        magic-export-genesets.R --validate "/opt/magic/data/msigdb/${sp}/genesets.tsv.gz"; \
    done

# STRING tables. No network: the helper works from the local files only.
RUN --network=none \
    set -eu; \
    mkdir -p /opt/magic/data/string; \
    for sp in human:9606 mouse:10090; do \
        t="${sp#*:}"; \
        magic-export-string.R \
            --links "/build/src/string/${t}.protein.links.v12.0.txt.gz" \
            --info "/build/src/string/${t}.protein.info.v12.0.txt.gz" \
            --aliases "/build/src/string/${t}.protein.aliases.v12.0.txt.gz" \
            --score_floor 400 --outdir "/opt/magic/data/string/${sp%%:*}" \
            --manifest /opt/magic/data/string/MANIFEST.json \
            --source_url_base https://stringdb-downloads.org/download; \
    done

COPY --chown=root:root --chmod=0644 ATTRIBUTION.md /opt/magic/data/ATTRIBUTION.md

RUN chown -R root:root /opt/magic/data && chmod -R a+rX,go-w /opt/magic/data

# ---------------------------------------------------------------------------------------------
# Final image: env plus /opt/magic/data and /opt/quarto only.
# ---------------------------------------------------------------------------------------------
FROM env

COPY --from=data /opt/magic/data /opt/magic/data
COPY --from=quarto /opt/quarto /opt/quarto

USER mambauser
WORKDIR /tmp
ENTRYPOINT []
CMD ["/bin/bash"]
