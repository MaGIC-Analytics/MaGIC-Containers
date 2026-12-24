"""Compare the round-trip .h5ad files with the original, slot by slot (Python anndata side).

Usage: python -I compare.py <work directory>

Reads original.h5ad and the four files written by roundtrip.R (via_sce_default, via_sce_counts,
via_seurat_default, via_seurat_counts; a missing file is reported as such) and writes
roundtrip_table.tsv and roundtrip_table.md: one row per slot (X, each layer, obs_names,
var_names, each obs and var column, each obsm entry, each uns key), with the original's dtype and
on-disk encoding, and for each round trip whether the values survived and with which dtype and
encoding. X that comes back as layers["X"] is reported as moved. Exit status 1 when the names do
not survive every round trip, or X does not come back as X through both "counts" variants.
"""

import sys
from pathlib import Path

import anndata
import h5py
import numpy as np
import pandas as pd
import scipy.sparse as sp

work = Path(sys.argv[1])
VARIANTS = ["via SCE (default)", "via SCE (counts)", "via Seurat (default)", "via Seurat (counts)"]
paths = {"original": work / "original.h5ad"}
for v in VARIANTS:
    obj, mapping = v[4:].split(" (")
    paths[v] = work / f"via_{obj.lower()}_{mapping.rstrip(')')}.h5ad"


def encoding(f, key):
    if f is None or key not in f:
        return None
    a = f[key].attrs
    return str(a.get("encoding-type", "")) or ("dataset" if isinstance(f[key], h5py.Dataset) else "group")


def as_dense(x):
    if sp.issparse(x):
        return x.toarray()
    return np.asarray(x)


def kind(x):
    if x is None:
        return "-"
    if sp.issparse(x):
        return f"{x.format} {x.dtype}"
    if isinstance(x, pd.Series):
        return str(x.dtype)
    if isinstance(x, np.ndarray):
        return f"ndarray {x.dtype}"
    return type(x).__name__


def same_values(a, b):
    try:
        if isinstance(a, pd.Series) or isinstance(b, pd.Series):
            sa = pd.Series(a).reset_index(drop=True)
            sb = pd.Series(b).reset_index(drop=True)
            if len(sa) != len(sb):
                return False
            na_a, na_b = sa.isna().to_numpy(), sb.isna().to_numpy()
            if not np.array_equal(na_a, na_b):
                return False
            va = sa[~na_a].astype(object).map(lambda v: v.item() if hasattr(v, "item") else v).to_list()
            vb = sb[~na_b].astype(object).map(lambda v: v.item() if hasattr(v, "item") else v).to_list()
            if all(isinstance(v, (int, float, np.number, bool)) for v in va + vb):
                return np.allclose(np.asarray(va, dtype=float), np.asarray(vb, dtype=float), rtol=1e-6, atol=1e-6)
            return [str(v) for v in va] == [str(v) for v in vb]
        if isinstance(a, (np.ndarray,)) or sp.issparse(a):
            da, db = as_dense(a), as_dense(b)
            if da.shape != db.shape:
                return False
            if da.dtype.kind in "OUS" or db.dtype.kind in "OUS":
                return [str(v) for v in da.ravel()] == [str(v) for v in db.ravel()]
            return np.allclose(da.astype(float), db.astype(float), rtol=1e-6, atol=1e-6)
        return str(a) == str(b) or (np.isscalar(a) and np.isscalar(b) and np.isclose(float(a), float(b)))
    except Exception:  # noqa: BLE001 - any failure to compare is reported as a difference
        return False


ads, h5s = {}, {}
for name, p in paths.items():
    if p.exists():
        ads[name] = anndata.read_h5ad(p)
        h5s[name] = h5py.File(p, "r")
    else:
        ads[name] = None
        h5s[name] = None
orig = ads["original"]

slots = [("X", "X", lambda a: a.X)]
slots += [(f"layers/{k}", f"layers/{k}", (lambda k: lambda a: a.layers[k] if k in a.layers else None)(k)) for k in orig.layers.keys() if k is not None]
slots += [("obs_names", "obs/_index", lambda a: pd.Series(list(a.obs_names))),
          ("var_names", "var/_index", lambda a: pd.Series(list(a.var_names)))]
slots += [(f"obs/{c}", f"obs/{c}", (lambda c: lambda a: a.obs[c] if c in a.obs else None)(c)) for c in orig.obs.columns]
slots += [(f"var/{c}", f"var/{c}", (lambda c: lambda a: a.var[c] if c in a.var else None)(c)) for c in orig.var.columns]
slots += [(f"obsm/{k}", f"obsm/{k}", (lambda k: lambda a: a.obsm[k] if k in a.obsm else None)(k)) for k in orig.obsm]
slots += [(f"uns/{k}", f"uns/{k}", (lambda k: lambda a: a.uns[k] if k in a.uns else None)(k)) for k in orig.uns]

rows, added = [], []
for label, h5key, get in slots:
    o = get(orig)
    row = {"slot": label, "original": f"{kind(o)} [{encoding(h5s['original'], h5key)}]"}
    for name in VARIANTS:
        a = ads[name]
        if a is None:
            row[name] = "file not written"
            continue
        if label == "X" and (a.X is None or a.n_obs * a.n_vars == 0 or a.X.shape != orig.X.shape):
            if "X" in a.layers:
                ok = same_values(o, a.layers["X"])
                row[name] = f"X empty; moved to layers/X: {'same values' if ok else 'VALUES DIFFER'}; {kind(a.layers['X'])} [{encoding(h5s[name], 'layers/X')}]"
            else:
                row[name] = "lost"
            continue
        try:
            v = get(a)
        except Exception:  # noqa: BLE001
            v = None
        key = h5key
        if label == "obs_names":
            key = "obs/" + str(h5s[name]["obs"].attrs.get("_index", "_index"))
        if label == "var_names":
            key = "var/" + str(h5s[name]["var"].attrs.get("_index", "_index"))
        if v is None:
            extra = ""
            if label.startswith(("obs/", "var/", "obsm/", "uns/", "layers/")):
                group = label.split("/")[0]
                have = [k for k in getattr(a, group).keys() if k is not None] if group in ("obsm", "uns", "layers") else list(getattr(a, group).columns)
                extra = f" (present: {', '.join(map(str, have)) or 'none'})"
            row[name] = "lost" + extra
        else:
            ok = same_values(o, v)
            row[name] = f"{'same values' if ok else 'VALUES DIFFER'}; {kind(v)} [{encoding(h5s[name], key)}]"
    rows.append(row)

for name in VARIANTS:
    a = ads[name]
    if a is None:
        continue
    extra_obs = [c for c in a.obs.columns if c not in orig.obs.columns]
    extra_var = [c for c in a.var.columns if c not in orig.var.columns]
    extra_layers = [k for k in a.layers.keys() if k is not None and k not in orig.layers]
    extra_obsm = [k for k in a.obsm if k not in orig.obsm]
    extra_uns = [k for k in a.uns if k not in orig.uns]
    added.append(f"{name}: obs {extra_obs}; var {extra_var}; layers {extra_layers}; obsm {extra_obsm}; uns {extra_uns}")

tab = pd.DataFrame(rows).fillna("")
tab.to_csv(work / "roundtrip_table.tsv", sep="\t", index=False)
with open(work / "roundtrip_table.md", "w") as fh:
    cols = list(tab.columns)
    fh.write("| " + " | ".join(cols) + " |\n|" + "---|" * len(cols) + "\n")
    for _, r in tab.iterrows():
        fh.write("| " + " | ".join(str(r[c]).replace("|", "/") for c in cols) + " |\n")
print(tab.to_string(index=False))

for line in added:
    print("added by the round trip:", line)
with open(work / "roundtrip_table.md", "a") as fh:
    fh.write("\nAdded by the round trip (slots the original does not have):\n\n")
    for line in added:
        fh.write(f"- {line}\n")
core = tab.set_index("slot")
bad = [(s, n) for s in ("obs_names", "var_names") for n in VARIANTS if not str(core.loc[s, n]).startswith("same values")]
bad += [("X", n) for n in ("via SCE (counts)", "via Seurat (counts)") if not str(core.loc["X", n]).startswith("same values")]
if bad:
    print("core slots not preserved:", bad)
    sys.exit(1)
