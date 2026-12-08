#!/usr/bin/env nextflow
/*
 * nfx acceptance fixture: one Docker task that reports where and how it ran.
 *
 *   --staged_file <path>   input file; without it the workflow writes one into the JVM temp
 *                          directory (java.io.tmpdir of the Nextflow JVM)
 *   --fail                 make the task exit with status 3
 *   --outdir <dir>         where the probe file is published
 */

params {
    staged_file: String = ''
    fail: Boolean = false
    outdir: String = 'results'
}

process PROBE {
    tag "${meta.id}"
    label 'process_single'
    container 'community.wave.seqera.io/library/python:3.14.5--de7566bbce1bfa41'
    publishDir "${params.outdir}/probe", mode: 'copy'

    input:
    tuple val(meta), path(infile)
    val fail_task

    output:
    tuple val(meta), path("${meta.id}.probe.txt"), emit: probe
    path "versions.yml", emit: versions

    script:
    def exit_code = fail_task ? 3 : 0
    """
    python3 - "${infile}" "${meta.id}.probe.txt" <<'PY'
    import hashlib, os, platform, sys
    src, out = sys.argv[1], sys.argv[2]
    data = open(src, 'rb').read()
    with open(out, 'w') as fh:
        fh.write('python=' + platform.python_version() + '\\n')
        fh.write('realpath=' + os.path.realpath(src) + '\\n')
        fh.write('sha256=' + hashlib.sha256(data).hexdigest() + '\\n')
        fh.write('content=' + data.decode('utf-8', 'replace').strip() + '\\n')
    PY
    cat ${meta.id}.probe.txt

    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        python: \$(python3 -c 'import platform; print(platform.python_version())')
    END_VERSIONS
    exit ${exit_code}
    """

    stub:
    """
    touch ${meta.id}.probe.txt
    cat <<-END_VERSIONS > versions.yml
    "${task.process}":
        python: stub
    END_VERSIONS
    """
}

workflow {
    main:
    def infile = params.staged_file
        ? file(params.staged_file, checkIfExists: true)
        : file("${System.getProperty('java.io.tmpdir')}/nfx_jvm_tmp_${workflow.sessionId}.txt")
    if( !params.staged_file ) {
        infile.text = "created-in-jvm-tmpdir\n"
    }
    PROBE(channel.of([[id: 'PRJ000_S01', single_end: false], infile]), params.fail)
    PROBE.out.probe.subscribe { _meta, probe -> println(probe.text) }
}
