/*
 * nfx acceptance fixture: a module-shaped process for nf-test.
 * Writes the task image's Python version, the real path, SHA-256 and content of its input.
 */

process NFX_PROBE {
    tag "${meta.id}"
    label 'process_single'
    container 'community.wave.seqera.io/library/python:3.14.5--de7566bbce1bfa41'

    input:
    tuple val(meta), path(infile)

    output:
    tuple val(meta), path("${meta.id}.probe.txt"), emit: probe
    path "versions.yml", emit: versions

    script:
    """
    python3 - "${infile}" "${meta.id}.probe.txt" <<'PY'
    import hashlib, os, platform, sys
    src, out = sys.argv[1], sys.argv[2]
    data = open(src, 'rb').read()
    with open(out, 'w') as fh:
        fh.write('python=' + platform.python_version() + '\\n')
        fh.write('realpath=' + os.path.realpath(src) + '\\n')
        fh.write('sha256=' + hashlib.sha256(data).hexdigest() + '\\n')
    PY

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        python: \$(python3 -c 'import platform; print(platform.python_version())')
    END_VERSIONS
    """

    stub:
    """
    echo 'stub=true' > ${meta.id}.probe.txt
    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        python: stub
    END_VERSIONS
    """
}
