#!/usr/bin/env bash
# In-container checks for magic-py-popv. Run by tests/smoke.sh (Docker) and
# tests/smoke_apptainer.sh (Apptainer); both hold the image to these same checks.
#
# Usage (inside the container): bash /magic-tests/checks.sh <docker|apptainer>
#   /magic-tests                              this tests/ directory, read-only
#   /magic-lock/environment.lock.txt          the image's conda lock, read-only
#   /magic-lock/requirements.pip.lock.txt     the image's PyPI lock, read-only
#   current directory                         a fresh writable scratch directory
#   MAGIC_EXPECT_GPU=1                        the caller gave the container a GPU: check gpu
#                                             runs the synthetic popV test on CUDA and fails
#                                             when no device is visible
# Prints one "PASS <check>" or "FAIL <check>: <detail>" line per check; exit status 1 if any
# check failed.
#
# HOME is left as the engine sets it (read-only under both smoke scripts). The image sets no
# cache variable; the checks that run popV set what a caller must export (README.md, "What a
# caller exports"), and check caller_variables shows that each of them is needed.

set -uo pipefail

ENGINE="${1:-docker}"
TESTS=/magic-tests
LOCK=/magic-lock/environment.lock.txt
PIPLOCK=/magic-lock/requirements.pip.lock.txt
WORK="$PWD"
export TMPDIR="$WORK/.tmp"
mkdir -p "$TMPDIR"

# Python modules that must import (import names). Extend this list when a package is added.
LIBRARIES=(
    popv popv.hub popv.algorithms popv.annotation popv.preprocessing
    scvi scanpy anndata mudata celltypist bbknn harmonypy scanorama faiss xgboost
    OnClass tensorflow keras tensorboard google.protobuf
    sentence_transformers transformers huggingface_hub cellxgene_census tiledbsoma
    torch lightning pyro skmisc pynndescent umap leidenalg igraph sklearn numba
    numpy scipy pandas h5py matplotlib
)
PYTHON_EXPECT=3.12
POPV_EXPECT=0.6.1
ANNDATA_EXPECT=0.12.19
PYNNDESCENT_EXPECT=0.5.13
TENSORFLOW_EXPECT=2.17.1
TORCH_CUDA_EXPECT=12.9
# GPU architectures PyTorch must carry kernels for: A100 (sm_80), RTX 5080 (sm_120). L40S
# (compute capability 8.9) runs the sm_86 kernels.
ARCH_EXPECT="sm_80 sm_86 sm_120"

# Lock export command (identical in README.md, section "Lock export command").
lock_export() {
    micromamba env export -p /opt/conda --explicit --md5
}

# What a caller exports before running popV (README.md, "What a caller exports"): numba's
# cache folder (scanpy compiles cached functions at import; required with a read-only HOME),
# CellTypist's folder (created at import; required), Keras's home folder (created at import;
# without it Keras writes /tmp/.keras) and Matplotlib's config and cache folder (without it a
# throw-away folder per process and a warning). TMPDIR is set by the caller as well; torch
# keeps its compile cache there.
CALLER_VARS=(NUMBA_CACHE_DIR MPLCONFIGDIR CELLTYPIST_FOLDER KERAS_HOME)
caller_env() {
    export NUMBA_CACHE_DIR="$1/.numba"
    export MPLCONFIGDIR="$1/.mpl"
    export CELLTYPIST_FOLDER="$1/.celltypist"
    export KERAS_HOME="$1/.keras"
    mkdir -p "$NUMBA_CACHE_DIR" "$MPLCONFIGDIR" "$CELLTYPIST_FOLDER" "$KERAS_HOME"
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
    for t in python bash ps micromamba; do
        p="$(command -v "$t")" || { echo "$t not on PATH ($PATH)"; return 1; }
        echo "$t -> $p"
    done
    [[ "${CONDA_PREFIX:-}" == /opt/conda ]] || { echo "CONDA_PREFIX is '${CONDA_PREFIX:-}', expected /opt/conda"; return 1; }
    [[ -z "${CONDA_DEFAULT_ENV:-}" ]] || { echo "CONDA_DEFAULT_ENV is set: conda activation leaked in"; return 1; }
    ps -p $$ >/dev/null || { echo "ps does not work"; return 1; }
    local v
    v="$(env -i /opt/conda/bin/python -c 'import sys, torch, tensorflow; print("%d.%d.%d" % sys.version_info[:3])' 2>/dev/null)" || { echo "python from an empty environment cannot import torch and tensorflow"; return 1; }
    [[ "$v" == "$PYTHON_EXPECT".* ]] || { echo "Python is $v, expected $PYTHON_EXPECT.x"; return 1; }
    echo "NOTE: Python $v from an empty environment imports torch and tensorflow"
}

# Every module imports with an audit hook on every socket and URL event: none may occur. Then
# every entry point of every pip-installed distribution loads, and the pinned versions hold.
check_libraries_load() {
    ( caller_env "$WORK/libs"; python - "$TORCH_CUDA_EXPECT" "$ARCH_EXPECT" \
        "$POPV_EXPECT $ANNDATA_EXPECT $PYNNDESCENT_EXPECT $TENSORFLOW_EXPECT" "${LIBRARIES[@]}" <<'EOF'
import sys

events = []
WATCH = ("socket.connect", "socket.getaddrinfo", "socket.gethostbyname", "socket.gethostbyaddr",
         "urllib.Request", "http.client.connect", "socket.sendto")
sys.addaudithook(lambda e, a: events.append((e, repr(a)[:120])) if e in WATCH else None)

import importlib
import importlib.metadata as md
import warnings

warnings.filterwarnings("ignore")
torch_cuda_expect, arch_expect = sys.argv[1], sys.argv[2].split()
popv_x, anndata_x, pynnd_x, tf_x = sys.argv[3].split()
libs = sys.argv[4:]
bad = []
for name in libs:
    try:
        importlib.import_module(name)
    except Exception as err:  # report every failure, not only the first
        print(f"{name}: {type(err).__name__}: {err}")
        bad.append(name)
print(f"loaded {len(libs) - len(bad)} of {len(libs)}")
eps = 0
for dist in md.distributions():
    if (dist.read_text("INSTALLER") or "").strip() != "pip":
        continue
    for ep in dist.entry_points:
        try:
            ep.load()
            eps += 1
        except Exception as err:
            print(f"entry point {ep.name} ({dist.metadata['Name']}): {type(err).__name__}: {err}")
            bad.append(ep.name)
if events:
    print(f"{len(events)} network events during imports: {events[:3]}")
    bad.append("network")
want = {"popv": popv_x, "anndata": anndata_x, "pynndescent": pynnd_x, "tensorflow-cpu": tf_x}
for d, v in want.items():
    if md.version(d) != v:
        print(f"{d} is {md.version(d)}, expected {v}")
        bad.append(d)
import tensorflow as tf
import torch
if tf.test.is_built_with_cuda():
    print("TensorFlow is built with CUDA; this image must carry the CPU build only")
    bad.append("tensorflow-cuda")
arch = torch._C._cuda_getArchFlags().split()
if torch.version.cuda != torch_cuda_expect:
    print(f"torch is built for CUDA {torch.version.cuda}, expected {torch_cuda_expect}")
    bad.append("torch-cuda")
missing = [a for a in arch_expect if a not in arch]
if missing:
    print("torch has no kernels for", " ".join(missing))
    bad.append("torch-arch")
if bad:
    print("failed:", " ".join(bad))
    sys.exit(1)
print(f"NOTE: {len(libs)} modules and {eps} pip entry points load with 0 network events; "
      f"python {sys.version.split()[0]}, popv {md.version('popv')}, scvi-tools {md.version('scvi-tools')}, "
      f"anndata {md.version('anndata')}, scanpy {md.version('scanpy')}, pynndescent {md.version('pynndescent')}, "
      f"numpy {md.version('numpy')}, tensorflow-cpu {tf.__version__} (CUDA build: no), torch "
      f"{torch.__version__} (CUDA {torch.version.cuda}, cuDNN {torch.backends.cudnn.version()}; "
      f"kernels for {' '.join(arch)})")
EOF
    )
}

check_read_only_non_root() {
    local uid; uid="$(id -u)"
    [[ "$uid" != 0 ]] || { echo "running as root"; return 1; }
    if touch /opt/magic-write-probe 2>/dev/null || mkdir /opt/conda/magic-write-probe 2>/dev/null; then
        echo "writing under /opt succeeded"; return 1
    fi
    local ww nr
    ww="$(find /opt -xdev -perm -o+w ! -type l 2>/dev/null | head -n 5)"
    [[ -z "$ww" ]] || { echo "world-writable under /opt: $ww"; return 1; }
    nr="$(find /opt -xdev ! -perm -o+r ! -type l 2>/dev/null | head -n 5)"
    [[ -z "$nr" ]] || { echo "not world-readable under /opt: $nr"; return 1; }
    # Ownership is only meaningful under Docker: an unprivileged Apptainer conversion of a
    # docker-daemon: image shows every file as owned by the calling user.
    if [[ "$ENGINE" == docker ]]; then
        nr="$(find /opt -xdev ! -user root 2>/dev/null | head -n 5)"
        [[ -z "$nr" ]] || { echo "not owned by root under /opt: $nr"; return 1; }
    fi
    local home_w=no
    [[ -w "${HOME:-/nonexistent}" ]] && home_w=yes
    echo "NOTE: uid $uid, /opt read-only and world-readable; HOME ${HOME:-unset} writable: $home_w"
}

check_lock_matches_image() {
    local img lock
    img="$(lock_export)" || { echo "lock export failed"; return 1; }
    img="$(printf '%s\n' "$img" | grep -v '^[#@]' | sort)"
    lock="$(grep -v '^[#@]' "$LOCK" | sort)"
    [[ -n "$lock" ]] || { echo "lock file is empty"; return 1; }
    if [[ "$img" != "$lock" ]]; then
        diff <(printf '%s\n' "$lock") <(printf '%s\n' "$img") | head -n 10
        return 1
    fi
    grep -q '/procps-ng-' <<<"$img" || { echo "procps-ng missing from the image"; return 1; }
    grep -q '/pynndescent-0\.5\.13-' <<<"$img" || { echo "pynndescent 0.5.13 missing from the image"; return 1; }
    echo "NOTE: $(wc -l <<<"$img") conda packages match"
}

# The distributions pip installed are exactly the name==version lines of the PyPI lock.
check_pip_lock_matches_image() {
    python -I - "$PIPLOCK" <<'EOF'
import importlib.metadata as md
import re
import sys

from packaging.utils import canonicalize_name

lock = {}
for line in open(sys.argv[1]):
    m = re.match(r"^([A-Za-z0-9_.-]+)==(\S+)", line.split("#", 1)[0].strip())
    if m:
        lock[canonicalize_name(m.group(1))] = m.group(2)
img = {canonicalize_name(d.metadata["Name"]): d.version for d in md.distributions()
       if (d.read_text("INSTALLER") or "").strip() == "pip"}
if not lock:
    sys.exit("the PyPI lock is empty")
if img != lock:
    for k in sorted(set(lock) | set(img)):
        if lock.get(k) != img.get(k):
            print(f"{k}: lock {lock.get(k)}, image {img.get(k)}")
    sys.exit(1)
print(f"NOTE: {len(img)} pip-installed distributions equal the PyPI lock: "
      + ", ".join(f"{k} {v}" for k, v in sorted(img.items())))
EOF
}

check_pip_check_filtered() {
    python -I "$TESTS/pip_check_filtered.py" "$PIPLOCK"
}

# No popV model, no ontology file, no CellTypist or language model anywhere in the image.
check_no_model_or_ontology() {
    local hits
    hits="$(find / -xdev \( -path /proc -o -path /sys -o -path /dev -o -path /magic-tests \
            -o -path /magic-lock -o -path "$WORK" -o -path /scratch -o -path /tmp \) -prune -o \
        \( -name 'cl_popv.json' -o -name 'cl.ontology' -o -name 'cl.ontology.nlp.emb' \
           -o -name 'cl.obo' -o -name 'cl.owl' -o -name 'cl.json' \
           -o -name 'minified_ref_adata.h5ad' -o -name 'ref_adata.h5ad' -o -name 'ref_labels.csv' \
           -o -name 'OnClass.npz' -o -name 'OnClass.meta' -o -name 'obo_dag.joblib' \
           -o -name 'svm_classifier.joblib' -o -name 'rf_classifier.joblib' \
           -o -name 'xgboost_classifier.model' -o -name 'celltypist.pkl' \
           -o -name 'faiss_index.index' -o -name '*_knn_classifier.index' \
           -o -name 'Immune_All_*.pkl' -o -name '*.safetensors' -o -name 'pytorch_model.bin' \
           -o -name 'config_sentence_transformers.json' -o -type d -name 'models--*' \
           -o -type d -name '.celltypist' \) -print 2>/dev/null | head -n 20)"
    [[ -z "$hits" ]] || { echo "model or ontology files in the image: $hits"; return 1; }
    # Any .h5ad in the image must be a dataset a package ships for its own tests or examples.
    local h5ad other
    h5ad="$(find /opt -xdev -name '*.h5ad' 2>/dev/null)"
    other="$(grep -v -E '^/opt/conda/lib/python3\.12/site-packages/(scanpy/datasets|anndata/tests|scvi/data)/' <<<"$h5ad" | grep -v '^$')"
    [[ -z "$other" ]] || { echo "unexpected .h5ad files: $other"; return 1; }
    echo "NOTE: no popV model, ontology, CellTypist model or language model file; $(grep -c . <<<"$h5ad") .h5ad file(s), all package example data"
}

check_thread_caps() {
    local v
    for v in OMP_NUM_THREADS OPENBLAS_NUM_THREADS MKL_NUM_THREADS; do
        [[ "${!v:-}" == 1 ]] || { echo "$v is '${!v:-}', expected 1"; return 1; }
    done
    local n; n="$(python -c 'import torch; print(torch.get_num_threads())')" || return 1
    [[ "$n" == 1 ]] || { echo "torch uses $n threads, expected 1"; return 1; }
    echo "NOTE: thread variables 1, torch intra-op threads $n"
}

check_user_site_blocked() {
    local home="$WORK/planted_home" site
    site="$home/.local/lib/python$PYTHON_EXPECT/site-packages"
    mkdir -p "$site" || return 1
    printf 'MARK = "planted"\n' > "$site/magic_user_site_probe.py"
    [[ "${PYTHONNOUSERSITE:-}" == 1 ]] || { echo "PYTHONNOUSERSITE is '${PYTHONNOUSERSITE:-}', expected 1"; return 1; }
    if HOME="$home" python -c 'import magic_user_site_probe' 2>/dev/null; then
        echo "a module under $site is importable"; return 1
    fi
    # Control: without PYTHONNOUSERSITE the planted module is found, so the probe is real.
    HOME="$home" env -u PYTHONNOUSERSITE python -c 'import magic_user_site_probe' 2>/dev/null \
        || { echo "control failed: the planted module is not importable even without PYTHONNOUSERSITE"; return 1; }
    echo "NOTE: planted module ignored with PYTHONNOUSERSITE=1, found without it"
}

# With HOME read-only, each caller variable is left out in turn (the others set, TMPDIR in the
# work folder) and its effect is shown: without NUMBA_CACHE_DIR or CELLTYPIST_FOLDER the import
# fails; without KERAS_HOME Keras writes /tmp/.keras; without MPLCONFIGDIR Matplotlib makes a
# throw-away config folder and warns. With all four the import succeeds, writes nothing to /tmp,
# and torch's compile cache goes to TMPDIR. Each case runs in a fresh process and folder.
caller_import() { # caller_import <dir> [variable to leave out]; prints the output, returns python's status
    mkdir -p "$1" && cd "$1" || return 1
    caller_env "$1"
    [[ -n "${2:-}" ]] && unset "$2"
    export TMPDIR="$1/tmp"; mkdir -p "$TMPDIR"
    python -c 'import popv, celltypist, keras, matplotlib.pyplot' 2>&1
}
check_caller_variables() {
    if [[ -w "${HOME:-/nonexistent}" ]]; then
        echo "HOME is writable; this check needs a read-only HOME"; return 1
    fi
    local out v
    snap() { find /tmp -mindepth 1 -maxdepth 2 2>/dev/null | grep -v -F "$WORK" | sort; }
    for v in NUMBA_CACHE_DIR CELLTYPIST_FOLDER; do
        if out="$( (caller_import "$WORK/callervars/without_$v" "$v") )"; then
            echo "import popv succeeded without $v; the README list is stale"; return 1
        fi
        grep -q -E 'cannot cache function|Read-only file system|Permission denied' <<<"$out" \
            || { echo "without $v the import failed for another reason: $(tail -n 2 <<<"$out")"; return 1; }
    done
    ( caller_import "$WORK/callervars/without_KERAS_HOME" KERAS_HOME >/dev/null ) \
        || { echo "import failed without KERAS_HOME"; return 1; }
    [[ -e /tmp/.keras ]] || { echo "without KERAS_HOME nothing was written to /tmp/.keras; the README list is stale"; return 1; }
    out="$( (caller_import "$WORK/callervars/without_MPLCONFIGDIR" MPLCONFIGDIR) )" \
        || { echo "import failed without MPLCONFIGDIR: $(tail -n 2 <<<"$out")"; return 1; }
    grep -q -i 'matplotlib created a temporary' <<<"$out" \
        || { echo "without MPLCONFIGDIR Matplotlib gave no temporary-folder warning; the README list is stale"; return 1; }
    local before after
    before="$(snap)"
    out="$( (caller_import "$WORK/callervars/all") )" || { echo "import fails with every caller variable set: $(tail -n 3 <<<"$out")"; return 1; }
    after="$(snap)"
    if [[ "$before" != "$after" ]]; then
        echo "with every caller variable set, files written to /tmp: $(comm -13 <(printf '%s\n' "$before") <(printf '%s\n' "$after") | head -n 5 | tr '\n' ' ')"
        return 1
    fi
    local inductor; inductor="$(find "$WORK/callervars/all/tmp" -maxdepth 1 -name 'torchinductor_*' -printf '%f ' 2>/dev/null)"
    echo "NOTE: read-only HOME: import fails without NUMBA_CACHE_DIR or CELLTYPIST_FOLDER; without KERAS_HOME Keras writes /tmp/.keras; without MPLCONFIGDIR Matplotlib warns and uses a throw-away folder; with ${CALLER_VARS[*]} the import writes nothing to /tmp${inductor:+ and torch writes ${inductor% } to TMPDIR}"
}

check_h5ad_crossing() {
    python -I "$TESTS/fixtures/crossing_h5ad.py" check "$TESTS/fixtures/anndata_0.14_crossing.h5ad"
}

popv_run() { # popv_run <dir> <cpu|gpu>
    ( caller_env "$1"; python "$TESTS/popv_synthetic.py" "$1/run" "$2" > "$1.log" 2>&1 ) \
        || { tail -n 15 "$1.log"; return 1; }
    grep -m1 '^NOTE: ' "$1.log"
}

check_popv_fast_cpu() {
    popv_run "$WORK/popv_cpu" cpu
}

check_gpu() {
    if [[ "${MAGIC_EXPECT_GPU:-0}" != 1 ]]; then
        python -c '
import torch
assert not torch.cuda.is_available(), "a CUDA device is visible although no GPU was requested"
print("NOTE: no GPU requested; torch.cuda.is_available() is False")'
        return
    fi
    local dev run
    dev="$(python "$TESTS/gpu_check.py")" || { echo "$dev"; return 1; }
    run="$(popv_run "$WORK/popv_gpu" gpu)" || { echo "$run"; return 1; }
    echo "NOTE: $(grep -m1 '^NOTE: ' <<<"$dev" | cut -c7-); popV $(grep -m1 '^NOTE: ' <<<"$run" | cut -c7-)"
}

# ---------------------------------------------------------------------------------------------
echo "checks: magic-py-popv (engine: $ENGINE, uid $(id -u), cwd $WORK, GPU expected: ${MAGIC_EXPECT_GPU:-0})"
run_check path_without_activation check_path_without_activation
run_check libraries_load check_libraries_load
run_check read_only_non_root check_read_only_non_root
run_check lock_matches_image check_lock_matches_image
run_check pip_lock_matches_image check_pip_lock_matches_image
run_check pip_check_filtered check_pip_check_filtered
run_check no_model_or_ontology check_no_model_or_ontology
run_check thread_caps check_thread_caps
run_check user_site_blocked check_user_site_blocked
run_check caller_variables check_caller_variables
run_check h5ad_crossing check_h5ad_crossing
run_check popv_fast_cpu check_popv_fast_cpu
run_check gpu check_gpu
exit "$failed"
