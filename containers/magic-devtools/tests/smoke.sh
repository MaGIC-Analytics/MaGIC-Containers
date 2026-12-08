#!/usr/bin/env bash
# Image-only smoke tests for magic-devtools (S1 to S3). Safe for CI: plain `docker run`, no
# Docker socket, no workspace mount, no nfx.
#
# Usage: tests/smoke.sh [IMAGE_REF]
#   IMAGE_REF defaults to ghcr.io/magic-analytics/magic-devtools:$(cat VERSION)
# Exit status 0 only when every case passed.

set -uo pipefail

here="$(cd -- "$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")" && pwd -P)"
version="$(tr -d '[:space:]' <"$here/../VERSION")"
IMG="${1:-ghcr.io/magic-analytics/magic-devtools:${version}}"

NXF_EXPECT="26.10.5"
NFT_EXPECT="0.9.5"
NFCORE_EXPECT="4.2.2"
DOCKER_EXPECT="29.10.1"
JAVA_EXPECT="21"
NXF_JAR="/opt/nextflow/framework/${NXF_EXPECT}/nextflow-${NXF_EXPECT}-one.jar"

passed=0
failed=0
report() { # report <case> <description> <ok:0|1> [reason]
    if [[ "$3" -eq 0 ]]; then
        printf 'PASS %s %s\n' "$1" "$2"
        passed=$((passed + 1))
    else
        printf 'FAIL %s %s %s\n' "$1" "$2" "${4:-}"
        failed=$((failed + 1))
    fi
}

if ! docker image inspect "$IMG" >/dev/null 2>&1; then
    echo "smoke: image $IMG not found" >&2
    exit 1
fi

# The same version checks, run inside the image; prints one 'bad: ...' line per mismatch.
read -r -d '' VERSION_CHECKS <<EOF
set -u
out=\$(nextflow -version 2>&1);      echo "\$out" | grep -q '${NXF_EXPECT}'    || echo "bad: nextflow -version: \$out"
out=\$(nf-test version 2>&1);        echo "\$out" | grep -q '${NFT_EXPECT}'    || echo "bad: nf-test version: \$out"
out=\$(nf-core --version 2>&1);      echo "\$out" | grep -q '${NFCORE_EXPECT}' || echo "bad: nf-core --version: \$out"
out=\$(docker --version 2>&1);       echo "\$out" | grep -q '${DOCKER_EXPECT}' || echo "bad: docker --version: \$out"
out=\$(java -version 2>&1);          echo "\$out" | grep -q 'version "${JAVA_EXPECT}' || echo "bad: java -version: \$out"
EOF

# S1: tool versions as root.
s1="$(docker run --rm --entrypoint bash "$IMG" -c "$VERSION_CHECKS" 2>&1)"
rc=$?
if [[ $rc -eq 0 && -z "$s1" ]]; then
    report S1 "tool versions as root" 0
else
    report S1 "tool versions as root" 1 "(rc=$rc) $(echo "$s1" | tr '\n' ' ')"
fi

# S2: any uid, no network, nothing downloaded.
s2_script="mkdir -p \"\$HOME\" && cd \"\$HOME\" && { $VERSION_CHECKS
}; test -e \"\$HOME/.nextflow/framework\" && echo 'bad: \$HOME/.nextflow/framework exists (a download happened)'; true"
s2="$(docker run --rm --user 12345:12345 --network none \
    -e HOME=/tmp/smoke-home -e USER=smoke -e NFCORE_NO_VERSION_CHECK=1 \
    --entrypoint bash "$IMG" -c "$s2_script" 2>&1)"
rc=$?
if [[ $rc -eq 0 && -z "$s2" ]]; then
    report S2 "any uid, offline, no download" 0
else
    report S2 "any uid, offline, no download" 1 "(rc=$rc) $(echo "$s2" | tr '\n' ' ')"
fi

# S3: layout.
s3=""
s3+="$(docker run --rm --user 12345:12345 --network none --entrypoint bash "$IMG" -c "
    test -r /usr/local/bin/nf-test.jar || echo 'bad: nf-test.jar not readable by uid 12345'
    test -r '$NXF_JAR' || echo 'bad: $NXF_JAR not readable by uid 12345'
    test \"\$NXF_DIST\" = /opt/nextflow/framework || echo \"bad: NXF_DIST=\$NXF_DIST\"
    test \"\$NXF_VER\" = '$NXF_EXPECT' || echo \"bad: NXF_VER=\$NXF_VER\"
    command -v dockerd >/dev/null 2>&1 && echo 'bad: dockerd is on PATH'
    true" 2>&1)"
entrypoint="$(docker image inspect "$IMG" --format '{{json .Config.Entrypoint}}')"
case "$entrypoint" in
    null | '[]') ;;
    *) s3+=" bad: entrypoint is $entrypoint" ;;
esac
if [[ -z "$s3" ]]; then
    report S3 "layout (jars readable, empty entrypoint, no dockerd)" 0
else
    report S3 "layout (jars readable, empty entrypoint, no dockerd)" 1 "$(echo "$s3" | tr '\n' ' ')"
fi

echo "smoke: ${passed} passed, ${failed} failed (${IMG})"
[[ $failed -eq 0 ]]
