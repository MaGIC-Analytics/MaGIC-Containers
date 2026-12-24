"""popV on synthetic data, offline: train a model folder, then annotate a query in `fast` mode.

Usage: python popv_synthetic.py <work_dir> <cpu|gpu>

1. A synthetic reference (3 cell types x 2 batches x 60 cells, 200 genes named like Ensembl
   IDs, 40 marker genes per type) and a query (3 x 30 cells, one batch), Poisson counts, seed 42.
2. A miniature ontology folder (six terms; `cl_popv.json`, `cl.ontology` and
   `cl.ontology.nlp.emb` with seeded random 64-dimensional label embeddings) stands in for the
   staged ontology files, so nothing is downloaded and no language model is needed.
3. `retrain` mode trains the six methods of popV's `fast` set into a model folder (scVI and
   scANVI for 3 epochs).
4. `fast` mode annotates the query from that folder, the way a staged model is used, with no
   method list (popV then runs its `fast` set).

An audit hook records every socket and URL event from start to end. Passes when the six methods
ran in `fast` mode, every query cell has a consensus prediction, the consensus labels at least
90% of the query cells correctly (the types are well separated) and nothing reached for the
network. Prints one line starting with "NOTE: ".
"""

import json
import os
import sys
import time

events = []


def hook(event, args):
    if event in ("socket.connect", "socket.getaddrinfo", "socket.gethostbyname",
                 "urllib.Request", "http.client.connect", "socket.sendto"):
        events.append((event, repr(args)[:160]))


sys.addaudithook(hook)
work, device = sys.argv[1], sys.argv[2]
os.makedirs(work, exist_ok=True)
os.chdir(work)
t_start = time.time()

import warnings  # noqa: E402

warnings.filterwarnings("ignore")
import anndata as ad  # noqa: E402
import numpy as np  # noqa: E402
import pandas as pd  # noqa: E402
import scipy.sparse as sp  # noqa: E402
import scvi  # noqa: E402
import popv  # noqa: E402
from popv.annotation import AlgorithmsNT  # noqa: E402

scvi.settings.seed = 42
rng = np.random.default_rng(42)
N_GENES = 200
TYPES = ["T cell", "B cell", "monocyte"]
FAST = list(AlgorithmsNT.FAST_ALGORITHMS)


def make(n_per_type, batches, prefix):
    X, lab, bat = [], [], []
    for b in batches:
        shift = rng.normal(0, 0.1, N_GENES)
        for k, t in enumerate(TYPES):
            mu = np.exp(rng.normal(0, 0.3, N_GENES) + shift)
            mu[k * 40:(k + 1) * 40] *= 8.0
            X.append(rng.poisson(mu, (n_per_type, N_GENES)))
            lab += [t] * n_per_type
            bat += [b] * n_per_type
    X = sp.csr_matrix(np.vstack(X).astype(np.float32))
    obs = pd.DataFrame({"cell_type": lab, "batch": bat},
                       index=[f"{prefix}__cell{i}" for i in range(X.shape[0])])
    var = pd.DataFrame(index=[f"ENSG{i:011d}" for i in range(N_GENES)])
    return ad.AnnData(X=X, obs=obs, var=var)


def write_ontology(folder):
    os.makedirs(folder, exist_ok=True)
    edges = [["T cell", "lymphocyte"], ["B cell", "lymphocyte"], ["lymphocyte", "leukocyte"],
             ["monocyte", "leukocyte"], ["leukocyte", "cell"]]
    labels = sorted({x for e in edges for x in e})
    ids = {lbl: f"CL:{9000000 + i:07d}" for i, lbl in enumerate(labels)}
    with open(os.path.join(folder, "cl_popv.json"), "w") as fh:
        json.dump({"nodes": [{"id": ids[x], "lbl": x, "type": "CLASS"} for x in labels],
                   "lbl_sentence": {x: f"{x}: synthetic term" for x in labels},
                   "id_2_lbl": {ids[x]: x for x in labels}, "lbl_2_id": ids,
                   "edges": [], "ct_edges": edges}, fh)
    with open(os.path.join(folder, "cl.ontology"), "w") as fh:
        fh.writelines(f"{a}\t{b}\n" for a, b in edges)
    emb_rng = np.random.default_rng(42)
    with open(os.path.join(folder, "cl.ontology.nlp.emb"), "w") as fh:
        for x in labels:
            fh.write(x + "\t" + "\t".join(f"{v:.6f}" for v in emb_rng.normal(size=64)) + "\n")


ref = make(60, ["PRJ042_B1", "PRJ042_B2"], "PRJ042_REF")
query = make(30, ["PRJ042_Q1"], "PRJ042_S01")
truth = query.obs["cell_type"].astype(str).copy()
query.obs = query.obs[["batch"]]
onto = os.path.join(work, "ontology")
models = os.path.join(work, "model")
write_ontology(onto)
accelerator = "gpu" if device == "gpu" else "cpu"
train = {"train_kwargs": {"max_epochs": 3, "accelerator": accelerator}}
kwargs = {"KNN_SCVI": dict(train), "SCANVI_POPV": dict(train)}

# 1. Train the model folder (retrain mode, the fast set only).
t0 = time.time()
proc = popv.preprocessing.Process_Query(
    query.copy(), ref.copy(), ref_labels_key="cell_type", ref_batch_key="batch",
    query_batch_key="batch", cl_obo_folder=onto, prediction_mode="retrain",
    unknown_celltype_label="unknown", n_samples_per_label=100,
    save_path_trained_models=models, hvg=None)
popv.annotation.annotate_data(proc.adata, methods=FAST,
                              methods_kwargs={k: dict(v) for k, v in kwargs.items()})
t_train = time.time() - t0

# 2. Annotate in fast mode from the model folder.
t0 = time.time()
n0 = len(events)
proc = popv.preprocessing.Process_Query(
    query.copy(), ref.copy(), ref_labels_key="cell_type", ref_batch_key="batch",
    query_batch_key="batch", cl_obo_folder=onto, prediction_mode="fast",
    unknown_celltype_label="unknown", n_samples_per_label=100,
    save_path_trained_models=models, hvg=None)
fast = proc.adata
popv.annotation.annotate_data(fast, save_path=os.path.join(work, "popv_output"),
                              methods_kwargs={k: dict(v) for k, v in kwargs.items()})
t_fast = time.time() - t0

bad = []
ran = list(fast.uns.get("methods", []))
if fast.uns.get("_prediction_mode") != "fast":
    bad.append(f"prediction mode {fast.uns.get('_prediction_mode')}, expected fast")
if sorted(ran) != sorted(FAST):
    bad.append(f"methods run {ran}, expected {FAST}")
q = fast.obs[fast.obs["_dataset"] == "query"]
pred = q["popv_prediction"].astype(str)
if len(q) != query.n_obs or pred.isin(["nan", "", "None"]).any():
    bad.append(f"{len(q)} query cells with predictions, expected {query.n_obs}")
acc = float((pred.values == truth.reindex(pred.index).values).mean())
if acc < 0.9:
    bad.append(f"consensus accuracy {acc:.3f} below 0.9")
if not os.path.isfile(os.path.join(work, "popv_output", "predictions.csv")):
    bad.append("popv_output/predictions.csv not written")
if events:
    bad.append(f"{len(events)} network events: {events[:3]}")
print(f"popv {popv.__version__}, scvi-tools {scvi.__version__}; train {t_train:.1f}s, "
      f"fast {t_fast:.1f}s; methods {ran}; consensus accuracy {acc:.3f}; network events "
      f"{len(events)}")
if bad:
    print("\n".join(bad))
    sys.exit(1)
print(f"NOTE: {device}: {len(ran)} methods in fast mode ({', '.join(ran)}) from a trained model "
      f"folder and the miniature ontology, {len(q)} query cells, consensus accuracy {acc:.3f}, "
      f"fast annotation {t_fast:.0f}s, 0 network events")
