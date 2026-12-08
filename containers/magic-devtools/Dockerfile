# magic-devtools: Nextflow, nf-test and nf-core/tools for the `nfx` wrapper.
#
# Used only by `nfx` (see ./nfx) on a workstation, against the host Docker daemon
# ("Docker outside of Docker"). Exempt from the environment.yml, micromamba and Apptainer
# rules (PLAN.md section 14.3 item 1).
#
# Build (host network, so the pinned download resolves):
#   docker build --network host -t ghcr.io/magic-analytics/magic-devtools:$(cat VERSION) .
#
# Tools: nf-core/tools 4.2.2, Nextflow 26.10.5, nf-test 0.9.5 (from the base image),
#        Docker CLI 29.10.1 (static client only; no daemon).

FROM nfcore/tools:4.2.2@sha256:21d28da130084ab31d81b1bcf0bab7487c1428fc9fd47218a355e4dabf0c53af

ARG DOCKER_CLI_VERSION=29.10.1
ARG DOCKER_CLI_SHA256=061642059fa7f2ed9b2f04a327a951cff4249585cf04b2661c2a6539197c9962
ARG NEXTFLOW_VERSION=26.10.5

LABEL org.opencontainers.image.title="magic-devtools" \
      org.opencontainers.image.description="Nextflow 26.10.5, nf-test 0.9.5, nf-core/tools 4.2.2 and the Docker CLI 29.10.1, for the nfx wrapper" \
      org.opencontainers.image.version="4.2.2-1"

USER root

# 1. Docker CLI: pinned static build, checksum verified in the same step, client binary only.
# 2. nf-test jar beside its launcher, so the launcher finds it without reading $HOME (/root is 700).
# 3. Nextflow runtime jar in a world-readable directory outside /root; NXF_DIST points at it,
#    so Nextflow starts as any uid without downloading anything.
RUN set -eu; \
    test "$(uname -m)" = "x86_64"; \
    dl="$(mktemp -d)"; \
    curl -fsSL -o "${dl}/docker.tgz" \
        "https://download.docker.com/linux/static/stable/x86_64/docker-${DOCKER_CLI_VERSION}.tgz"; \
    echo "${DOCKER_CLI_SHA256}  ${dl}/docker.tgz" | sha256sum -c -; \
    tar -xzf "${dl}/docker.tgz" -C "${dl}" docker/docker; \
    install -m 0755 "${dl}/docker/docker" /usr/local/bin/docker; \
    rm -rf "${dl}"; \
    install -m 0644 /root/.nf-test/nf-test.jar /usr/local/bin/nf-test.jar; \
    mkdir -p "/opt/nextflow/framework/${NEXTFLOW_VERSION}"; \
    install -m 0644 "/root/.nextflow/framework/${NEXTFLOW_VERSION}/nextflow-${NEXTFLOW_VERSION}-one.jar" \
        "/opt/nextflow/framework/${NEXTFLOW_VERSION}/"; \
    chmod -R a+rX /opt/nextflow /usr/local/bin/docker /usr/local/bin/nf-test.jar

ENV NXF_VER=26.10.5 \
    NXF_DIST=/opt/nextflow/framework

WORKDIR /
ENTRYPOINT []
CMD ["bash"]
