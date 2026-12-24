#!/usr/bin/env bash
# In-container checks for split-pipe. Run by tests/smoke.sh (Docker) and
# tests/smoke_apptainer.sh (Apptainer); both hold the image to these same checks. Both run the
# container without network.
#
# Usage (inside the container): bash /magic-tests/checks.sh <docker|apptainer>
#   /magic-tests                          this tests/ directory, read-only
#   /magic-lock/environment.lock.txt      the image's lock file, read-only
#   current directory                     a fresh writable scratch directory
# Prints one "PASS <check>" or "FAIL <check>: <detail>" line per check; exit status 1 if any
# check failed. MAGIC_SKIP_TESTRUN=1 skips the synthetic mkref, all and comb runs (about two
# minutes on 4 cores).

set -uo pipefail

ENGINE="${1:-docker}"
TESTS=/magic-tests
LOCK=/magic-lock/environment.lock.txt
WORK="$PWD"
export TMPDIR="$WORK/.tmp"
mkdir -p "$TMPDIR"

# What every caller of split-pipe provides (see README.md, "Calling split-pipe"): writable
# numba and Matplotlib cache directories, and a user name (Python's getpass needs one when the
# uid has no account in the image, as under Docker with --user).
export NUMBA_CACHE_DIR="$WORK/.numba_cache"
export MPLCONFIGDIR="$WORK/.mplconfig"
export USER="${USER:-smoketest}"
SP_OPTS=(--start_timeout 0 --nthreads 4)

SP_VERSION_EXPECT="split-pipe v1.9.0"
# Size in bytes of the release archive: no file of this size may exist in the image.
SP_ARCHIVE_BYTES=10818957
# sha256 of the licence agreement shipped in the release.
SP_LICENCE_SHA256=b136ce343db51bc73909d9266818f93fa689114ff8caa85a3099a731f6d11084
PY_MODULES=(numpy pandas polars pyarrow scipy matplotlib seaborn natsort h5py pysam scanpy anndata
            typing_extensions leidenalg igraph indexed_gzip jinja2 psutil python_calamine numba
            splitpipe splitpipe.cy_utils splitpipe.cy_sparse_encode splitpipe.immune_dir.get_edge)

# Lock export command (identical in README.md, section "Lock export command").
lock_export() {
    micromamba env export -p /opt/conda --explicit --md5
}

failed=0
run_check() { # run_check <name> <function>
    local name="$1" out rc
    out="$("$2" 2>&1)"
    rc=$?
    if [[ $rc -eq 0 ]]; then
        # A check may report one result line on success: "NOTE: <text>".
        local note; note="$(printf '%s\n' "$out" | grep -m1 '^NOTE: ' | cut -c7-)"
        printf 'PASS %s%s\n' "$name" "${note:+ ($note)}"
    else
        printf 'FAIL %s: %s\n' "$name" "$(printf '%s' "$out" | tail -n 15 | tr '\n' ' ')"
        failed=1
    fi
}

# ---------------------------------------------------------------------------------------------
check_path_without_activation() {
    local t p
    for t in split-pipe python python3 STAR samtools bgzip pigz gzip bash ps; do
        p="$(command -v "$t")" || { echo "$t not on PATH ($PATH)"; return 1; }
        echo "$t -> $p"
    done
    [[ "$(command -v split-pipe)" == /opt/conda/bin/split-pipe ]] || { echo "split-pipe is not /opt/conda/bin/split-pipe"; return 1; }
    [[ "$(head -n 1 /opt/conda/bin/split-pipe)" == '#!/opt/conda/bin/python'* ]] || { echo "split-pipe does not run /opt/conda/bin/python: $(head -n 1 /opt/conda/bin/split-pipe)"; return 1; }
    [[ -z "${CONDA_PREFIX:-}" && -z "${CONDA_DEFAULT_ENV:-}" ]] || { echo "conda activation variables are set"; return 1; }
    [[ "${PYTHONNOUSERSITE:-}" == 1 ]] || { echo "PYTHONNOUSERSITE is not 1"; return 1; }
    ps -p $$ >/dev/null || { echo "ps does not work"; return 1; }
    echo "NOTE: split-pipe, python, STAR, samtools, bgzip, pigz, gzip, ps resolve; ps works"
}

check_read_only_non_root() {
    local uid ww nr
    uid="$(id -u)"
    [[ "$uid" != 0 ]] || { echo "running as root"; return 1; }
    if touch /opt/magic-write-probe 2>/dev/null || mkdir /opt/conda/magic-write-probe 2>/dev/null; then
        echo "writing under /opt succeeded"; return 1
    fi
    ww="$(find /opt -xdev -perm -o+w ! -type l 2>/dev/null | head -n 5)"
    [[ -z "$ww" ]] || { echo "world-writable under /opt: $ww"; return 1; }
    nr="$(find /opt -xdev ! -perm -o+r ! -type l 2>/dev/null | head -n 5)"
    [[ -z "$nr" ]] || { echo "not world-readable under /opt: $nr"; return 1; }
    if [[ "$ENGINE" == docker ]]; then
        nr="$(find /opt -xdev ! -user root 2>/dev/null | head -n 5)"
        [[ -z "$nr" ]] || { echo "not owned by root under /opt: $nr"; return 1; }
    fi
    echo "NOTE: uid $uid; /opt read-only, world-readable, not world-writable"
}

check_lock_matches_image() {
    local img lock p
    img="$(lock_export)" || { echo "lock export failed"; return 1; }
    img="$(printf '%s\n' "$img" | grep -v '^[#@]' | sort)"
    lock="$(grep -v '^[#@]' "$LOCK" | sort)"
    [[ -n "$lock" ]] || { echo "lock file is empty"; return 1; }
    if [[ "$img" != "$lock" ]]; then
        diff <(printf '%s\n' "$lock") <(printf '%s\n' "$img") | head -n 10
        return 1
    fi
    for p in python star samtools htslib pigz procps-ng scanpy pysam numba; do
        grep -q "/$p-[0-9]" <<<"$img" || { echo "$p missing from the image"; return 1; }
    done
    echo "NOTE: $(wc -l <<<"$img") conda packages match; split-pipe is the only package installed by pip"
}

check_pip() {
    local out dists
    # The conda-forge package python-igraph is registered under its current name, igraph.
    out="$(python -m pip --no-cache-dir check 2>/dev/null)"
    [[ "$out" == "splitpipe 1.9.0 requires python-igraph, which is not installed." ]] || { echo "pip check: $out"; return 1; }
    dists="$(python -m pip list --format=freeze 2>/dev/null | grep -i '^splitpipe==')"
    [[ "$dists" == "splitpipe==1.9.0" ]] || { echo "splitpipe distribution: '$dists'"; return 1; }
    python -I -c 'import importlib.metadata as m, igraph; assert m.version("igraph") == igraph.__version__ == "1.0.0"' \
        || { echo "igraph 1.0.0 is not installed"; return 1; }
    echo "NOTE: splitpipe==1.9.0; pip check reports only the python-igraph name (installed as igraph 1.0.0)"
}

check_imports() {
    local mods
    mods="$(IFS=,; echo "${PY_MODULES[*]}")"
    python -I -c "
import importlib, sys
for m in '$mods'.split(','):
    importlib.import_module(m)
import splitpipe.cy_utils as c
print('NOTE: %d modules import, compiled extension at %s' % (len('$mods'.split(',')), c.__file__))
" || return 1
}

check_versions() {
    local v s t
    v="$(split-pipe -V 2>&1)" || { echo "split-pipe -V failed: $v"; return 1; }
    [[ "$v" == "$SP_VERSION_EXPECT" ]] || { echo "version: '$v', expected '$SP_VERSION_EXPECT'"; return 1; }
    s="$(STAR --version 2>&1)"; [[ "$s" == 2.7.11b ]] || { echo "STAR --version: $s"; return 1; }
    t="$(samtools --version | head -n 1)"; [[ "$t" == "samtools 1.24" ]] || { echo "samtools: $t"; return 1; }
    echo "NOTE: $v; STAR $s; $t; $(pigz --version 2>&1)"
}

check_listings() {
    local out bad=0
    out="$(split-pipe --help 2>&1)" || { echo "--help failed"; bad=1; }
    grep -q -- '--mode' <<<"$out" || { echo "--help lacks --mode"; bad=1; }
    out="$(split-pipe --explain 2>&1)" || { echo "--explain failed"; bad=1; }
    grep -qi 'mkref' <<<"$out" || { echo "--explain does not explain mkref"; bad=1; }
    out="$(split-pipe --kit_list 2>&1)" || { echo "--kit_list failed: $(tail -n 3 <<<"$out")"; bad=1; }
    grep -q 'There are 10 installed kits across 4 chemistries' <<<"$out" || { echo "--kit_list: $(head -n 4 <<<"$out")"; bad=1; }
    out="$(split-pipe --chem_list 2>&1)" || { echo "--chem_list failed"; bad=1; }
    grep -q 'MAX_WT_L_384' <<<"$out" || { echo "--chem_list lacks MAX_WT_L_384"; bad=1; }
    out="$(split-pipe --bc_list 2>&1)" || { echo "--bc_list failed"; bad=1; }
    grep -q 'There are 13 installed barcode sets' <<<"$out" || { echo "--bc_list: $(head -n 3 <<<"$out")"; bad=1; }
    [[ $bad -eq 0 ]] && echo "NOTE: --help, --explain, --kit_list (10 kits, 4 chemistries), --chem_list, --bc_list (13 sets)"
    return "$bad"
}

check_no_vendor_archive() {
    local hits
    hits="$(find / -xdev \( -name 'ParseBiosciences-Pipeline*' -o -name 'splitpipe-*.whl' -o -size "${SP_ARCHIVE_BYTES}c" \) -print 2>/dev/null | grep -vE '^/(proc|sys|dev|magic-tests|magic-lock)(/|$)' | head -n 5)"
    [[ -z "$hits" ]] || { echo "release archive or wheel found in the image: $hits"; return 1; }
    echo "NOTE: no release archive, no wheel, no file of ${SP_ARCHIVE_BYTES} bytes"
}

check_licence_present() {
    # The vendor's licence agreement travels with the software, as shipped in the release.
    local f=/opt/split-pipe/LICENSE/Parse_Biosciences_Software_License_Agreement_v1.4.pdf sum
    [[ -f "$f" && -r "$f" ]] || { echo "$f missing or not readable"; return 1; }
    [[ "$(head -c 5 "$f")" == "%PDF-" ]] || { echo "$f is not a PDF"; return 1; }
    sum="$(sha256sum "$f" | cut -c1-64)"
    [[ "$sum" == "$SP_LICENCE_SHA256" ]] || { echo "$f sha256 $sum, expected $SP_LICENCE_SHA256"; return 1; }
    echo "NOTE: $f ($(stat -c %s "$f") bytes, sha256 as in the release)"
}

check_needs_start_timeout() {
    # split-pipe records 'conda list' at start; the image has no conda command, so a run without
    # --start_timeout 0 stops. This check proves the reason for that option.
    local d="$WORK/no_start_timeout" out rc
    mkdir -p "$d"; cd "$d" || return 1
    printf '>chr1\nACGTACGTACGTACGTACGT\n' >one.fa
    printf 'chr1\tsynthetic\texon\t1\t20\t.\t+\t.\tgene_id "G1"; transcript_id "G1T";\n' >one.gtf
    out="$(split-pipe --mode mkref --genome_name one --fasta one.fa --genes one.gtf --output_dir ref --nthreads 1 2>&1)"; rc=$?
    [[ $rc -ne 0 ]] || { echo "run without --start_timeout 0 exited 0"; return 1; }
    grep -q 'Subprocess failed: conda list' <<<"$out" || { echo "failed for another reason: $(grep -m3 Problem <<<"$out")"; return 1; }
    echo "NOTE: without --start_timeout 0 the run stops: 'Problem: Subprocess failed: conda list'"
}

check_synthetic_run() {
    if [[ "${MAGIC_SKIP_TESTRUN:-0}" == 1 ]]; then echo "NOTE: skipped (MAGIC_SKIP_TESTRUN=1)"; return 0; fi
    local d="$WORK/synthetic" rc s f cells
    rm -rf "$d"; mkdir -p "$d"; cd "$d" || return 1
    python3 -I "$TESTS/make_synthetic_data.py" data >gen.log 2>&1 || { echo "data generation failed"; tail -n 5 gen.log; return 1; }
    # A 240 kb genome needs a small STAR suffix-array index; the release's default is sized for
    # mammalian genomes.
    printf 'mkref_star_args\t--genomeSAindexNbases,8,--genomeSAsparseD,1,--limitGenomeGenerateRAM,4000000000\n' >mkref.par
    split-pipe --mode mkref --genome_name synth --fasta data/genome.fa --genes data/genes.gtf \
        --output_dir genome --parfile mkref.par "${SP_OPTS[@]}" >mkref.log 2>&1; rc=$?
    [[ $rc -eq 0 ]] || { echo "mkref exited $rc"; grep -m5 Problem mkref.log; tail -n 5 mkref.log; return 1; }
    for s in sub1 sub2; do
        split-pipe --mode all --chemistry v3 --kit WT_mini --genome_dir genome \
            --fq1 data/synth_S1_R1_001.fastq.gz --fq2 data/synth_S1_R2_001.fastq.gz \
            --sample S1 A1-A6 --sample S2 A7-A12 --rseed 42 --output_dir "$s" "${SP_OPTS[@]}" >"$s.log" 2>&1; rc=$?
        [[ $rc -eq 0 ]] || { echo "all ($s) exited $rc"; grep -m5 Problem "$s.log"; tail -n 5 "$s.log"; return 1; }
        grep -q 'Finished successfully (0 problems)' "$s.log" || { echo "all ($s) did not finish cleanly"; return 1; }
    done
    split-pipe --mode comb --sublibraries sub1 sub2 --output_dir comb "${SP_OPTS[@]}" --rseed 42 >comb.log 2>&1; rc=$?
    [[ $rc -eq 0 ]] || { echo "comb exited $rc"; grep -m5 Problem comb.log; tail -n 5 comb.log; return 1; }
    for f in sub1/S1/DGE_filtered/count_matrix.mtx sub1/S1/DGE_filtered/cell_metadata.csv \
             sub1/S1/DGE_filtered/all_genes.csv sub1/S2/DGE_unfiltered/count_matrix.mtx \
             sub1/all-sample/DGE_filtered/count_matrix.mtx sub1/S1_analysis_summary.html \
             sub1/agg_sample_summary.csv sub1/process/barcode_headAligned_anno.bam \
             sub1/process/tscp_assignment.csv.gz comb/S1/DGE_filtered/count_matrix.mtx; do
        [[ -s "$f" ]] || { echo "missing output: $f"; return 1; }
    done
    grep -q '^%Rows=cells' sub1/S1/DGE_filtered/count_matrix.mtx || { echo "count_matrix.mtx is not cells x genes"; return 1; }
    cells="$(sed -n '3p' sub1/S1/DGE_filtered/count_matrix.mtx | awk '{print $1}')"
    [[ "$cells" -gt 0 ]] 2>/dev/null || { echo "no cells called for S1"; return 1; }
    echo "NOTE: mkref, all (two sublibraries) and comb exit 0 offline; S1 holds $cells cells x 40 genes (rows = cells)"
}

# ---------------------------------------------------------------------------------------------
echo "checks: split-pipe (engine: $ENGINE, uid $(id -u), cwd $WORK)"
run_check path_without_activation check_path_without_activation
run_check read_only_non_root check_read_only_non_root
run_check lock_matches_image check_lock_matches_image
run_check pip check_pip
run_check imports check_imports
run_check versions check_versions
run_check listings check_listings
run_check no_vendor_archive check_no_vendor_archive
run_check licence_present check_licence_present
run_check needs_start_timeout check_needs_start_timeout
run_check synthetic_run check_synthetic_run
exit "$failed"
