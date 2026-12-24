"""Write the .h5ad of the round-trip test (Python anndata side).

Usage: python -I make_h5ad.py <work directory>

12 cells by 8 genes, fixed seed. X: CSR int32 counts. layers["lognorm"]: CSR float32.
obs and var: one column of every kind anndata writes (categorical, float, integer, Boolean,
nullable Boolean and nullable integer with a missing value, strings with pandas' nullable
string dtype (with a missing value), strings as Python objects, strings with pandas' default
string dtype). obsm: X_pca (12 x 3) and X_umap (12 x 2). uns: a flat dictionary of scalars and
one string array. String columns are written as strings (no conversion to categoricals).
Writes original.h5ad and versions.json (Python package versions).
"""

import importlib.metadata
import json
import sys
from pathlib import Path

import anndata
import numpy as np
import pandas as pd
import scipy.sparse as sp

out = Path(sys.argv[1])
rng = np.random.default_rng(42)
n_obs, n_var = 12, 8

counts = rng.poisson(2.0, size=(n_obs, n_var)).astype(np.int32)
X = sp.csr_matrix(counts)
lognorm = sp.csr_matrix(np.log1p(counts / np.maximum(counts.sum(axis=1, keepdims=True), 1) * 1e4).astype(np.float32))


def columns(n, prefix):
    nb = pd.array([True, False] * (n // 2), dtype="boolean")
    nb[1] = pd.NA
    ni = pd.array(list(range(n)), dtype="Int32")
    ni[2] = pd.NA
    ns = pd.array([f"{prefix}s{i}" for i in range(n)], dtype=pd.StringDtype("python"))
    ns[3] = pd.NA
    return {
        "categorical": pd.Categorical(np.array(["a", "b", "c"])[np.arange(n) % 3], categories=["a", "b", "c"]),
        "float": rng.normal(size=n).astype(np.float64),
        "integer": np.arange(n, dtype=np.int64) * 10,
        "boolean": (np.arange(n) % 2 == 0),
        "nullable_boolean": nb,
        "nullable_integer": ni,
        "string_nullable": ns,
        "string_object": pd.Series([f"{prefix}o{i}" for i in range(n)], dtype=object).to_numpy(dtype=object),
        "string_default": pd.Series([f"{prefix}d{i}" for i in range(n)]),
    }


obs_names = [f"PRJ042_S01_C{i:02d}" for i in range(1, n_obs + 1)]
var_names = [f"GENE{j:02d}" for j in range(1, n_var + 1)]
obs = pd.DataFrame({k: (v.to_numpy() if isinstance(v, pd.Series) else v) for k, v in columns(n_obs, "c").items()}, index=pd.Index(obs_names))
var = pd.DataFrame({k: (v.to_numpy() if isinstance(v, pd.Series) else v) for k, v in columns(n_var, "g").items()}, index=pd.Index(var_names))
obs["string_object"] = pd.Series(obs["string_object"].tolist(), index=obs.index, dtype=object)
var["string_object"] = pd.Series(var["string_object"].tolist(), index=var.index, dtype=object)

adata = anndata.AnnData(
    X=X,
    obs=obs,
    var=var,
    layers={"lognorm": lognorm},
    obsm={"X_pca": rng.normal(size=(n_obs, 3)), "X_umap": rng.normal(size=(n_obs, 2))},
    uns={"title": "PRJ042 round trip", "seed": 42, "ratio": 0.25, "flag": True,
         "tags": np.array(["alpha", "beta"], dtype=object)},
)
if hasattr(anndata.settings, "allow_write_nullable_strings"):
    anndata.settings.allow_write_nullable_strings = True
# Strings stay strings: anndata would otherwise store string columns as categoricals.
adata.write_h5ad(out / "original.h5ad", convert_strings_to_categoricals=False)

versions = {p: importlib.metadata.version(p) for p in ("anndata", "h5py", "numpy", "pandas", "scipy")}
versions["python"] = sys.version.split()[0]
(out / "versions.json").write_text(json.dumps(versions, indent=1) + "\n")
print("wrote", out / "original.h5ad", versions)
