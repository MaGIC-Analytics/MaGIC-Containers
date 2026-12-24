#!/usr/bin/env bash
# Docker smoke test for this image (the only test script the CI workflow runs).
#
# Usage: [MAGIC_SMOKE_GPU=1] [MAGIC_ALLOW_UNPINNED_BASE=1] tests/smoke.sh [IMAGE_REF]
#   IMAGE_REF defaults to ghcr.io/magic-analytics/<image directory name>:$(cat VERSION)
#   MAGIC_SMOKE_GPU=1 gives the container all GPUs (--gpus all, needs the NVIDIA container
#   toolkit) and makes check gpu run the GPU work. Without it the container has no GPU and no
#   driver library, and check driverless_imports proves that every module imports.
#   MAGIC_ALLOW_UNPINNED_BASE=1 turns check base_digest_pinned into a note, for local builds
#   made before the base image has a registry digest. CI never sets it.
# Needs nothing but Docker and a checkout of magic-containers; works from any directory.
# Runs tests/checks.sh inside the image with: no network, a read-only root filesystem with a
# writable /tmp, the caller's uid:gid (no account in the image), the entrypoint bypassed, this
# tests/ directory and the lock files mounted read-only, and a fresh scratch working directory.
# Exit status 0 only when every check passed.

set -uo pipefail

here="$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd -P)"
imgdir="$(dirname -- "$here")"
name="$(basename -- "$imgdir")"
version="$(tr -d '[:space:]' <"$imgdir/VERSION")"
IMG="${1:-ghcr.io/magic-analytics/${name}:${version}}"

if ! docker image inspect "$IMG" >/dev/null 2>&1; then
    echo "FAIL image_present: $IMG not found in the local Docker daemon" >&2
    exit 1
fi

# The base image must be pinned by digest (Dockerfile, ARG MAGIC_BASE_DIGEST) before the image
# is published; the build records it in the label org.opencontainers.image.base.digest.
digest_rc=0
digest="$(docker image inspect --format '{{ index .Config.Labels "org.opencontainers.image.base.digest" }}' "$IMG")"
if [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]; then
    echo "PASS base_digest_pinned (base $digest)"
elif [[ "${MAGIC_ALLOW_UNPINNED_BASE:-0}" == 1 ]]; then
    echo "NOTE base_digest_pinned: PENDING, the base is pinned by tag only (allowed for this local run)"
else
    echo "FAIL base_digest_pinned: the base image is pinned by tag only; set ARG MAGIC_BASE_DIGEST in the Dockerfile"
    digest_rc=1
fi

gpu_args=()
if [[ "${MAGIC_SMOKE_GPU:-0}" == 1 ]]; then
    gpu_args=(--gpus all --env MAGIC_EXPECT_GPU=1)
fi
echo "smoke (docker${gpu_args:+, --gpus all}): $IMG"

# Scratch space lives on tmpfs mounts inside the container, so nothing is written on the host.
docker run --rm \
    --network none \
    --read-only \
    --tmpfs /tmp:rw,exec,mode=1777 \
    --tmpfs /scratch:rw,exec,mode=1777,size=8g \
    --shm-size 1g \
    --user "$(id -u):$(id -g)" \
    --entrypoint /bin/bash \
    "${gpu_args[@]}" \
    -v "$here:/magic-tests:ro" \
    -v "$imgdir/environment.lock.txt:/magic-lock/environment.lock.txt:ro" \
    -v "$imgdir/requirements.pip.lock.txt:/magic-lock/requirements.pip.lock.txt:ro" \
    -w /scratch \
    "$IMG" /magic-tests/checks.sh docker
rc=$?
[[ $digest_rc -eq 0 ]] || rc=1
if [[ $rc -eq 0 ]]; then echo "smoke (docker): all checks passed ($IMG)"; else echo "smoke (docker): FAILED ($IMG)"; fi
exit "$rc"
