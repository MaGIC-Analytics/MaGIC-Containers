"""Write the tiny synthetic AnnData fixture mock.h5ad and its expected values.

Usage: python make_mock_h5ad.py <output directory>

20 cells by 10 genes, fixed seed. X is a CSR sparse float32 matrix of small integer counts;
obs holds a categorical column (cell_type) and an integer column (n_counts); var holds a
string column (gene_symbol); obsm holds a 20 x 2 float64 matrix (X_umap). The expected
values are written to mock_expected.json beside the fixture.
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
n_obs, n_var = 20, 10

dense = rng.poisson(1.0, size=(n_obs, n_var)).astype(np.float32)
X = sp.csr_matrix(dense)
obs_names = [f"PRJ042_S01_C{i:02d}" for i in range(1, n_obs + 1)]
var_names = [f"GENE{j:02d}" for j in range(1, n_var + 1)]
cell_type = pd.Categorical(
    np.array(["Tcell", "Bcell", "Myeloid"])[np.arange(n_obs) % 3],
    categories=["Bcell", "Myeloid", "Tcell"],
)
obs = pd.DataFrame(
    {"cell_type": cell_type, "n_counts": dense.sum(axis=1).astype(np.int64)},
    index=pd.Index(obs_names),
)
var = pd.DataFrame({"gene_symbol": [f"Sym{j}" for j in range(1, n_var + 1)]}, index=pd.Index(var_names))
umap = rng.normal(size=(n_obs, 2))

adata = anndata.AnnData(X=X, obs=obs, var=var, obsm={"X_umap": umap})
adata.write_h5ad(out / "mock.h5ad")

# A few X cells (1-based row and column, as R indexes): four fixed positions spread over the
# matrix, plus the first two zeros in row-major order.
zeros = [(int(r) + 1, int(c) + 1) for r, c in zip(*np.nonzero(dense == 0))][:2]
cells = [(1, 1), (2, 3), (10, 10), (20, 4)] + zeros
expected = {
    "anndata_version": importlib.metadata.version("anndata"),
    "n_obs": n_obs,
    "n_vars": n_var,
    "obs_names_first": obs_names[0],
    "var_names_last": var_names[-1],
    "obs_cell_type": [str(v) for v in cell_type],
    "obs_cell_type_levels": list(cell_type.categories),
    "obs_n_counts": [int(v) for v in obs["n_counts"]],
    "var_gene_symbol": list(var["gene_symbol"]),
    "X_nnz": int(X.nnz),
    "X_sum": float(dense.sum()),
    "X_cells": [{"row": r, "col": c, "value": float(dense[r - 1, c - 1])} for r, c in cells],
    "obsm_X_umap_dim": [n_obs, 2],
    "obsm_X_umap_1_1": float(umap[0, 0]),
    "obsm_X_umap_20_2": float(umap[19, 1]),
}
(out / "mock_expected.json").write_text(json.dumps(expected, indent=2) + "\n")
