"""Write a tiny synthetic raw droplet matrix as .h5ad for the CellBender checks.

300 genes; 200 cells of three types (1,500 to 3,000 counts each, 90 % from the type's profile
and 10 % ambient) and 2,800 empty droplets that hold ambient counts only (5 to 60 counts).
Seeded (42), so every run writes the same matrix.

Usage: python synthetic_raw_matrix.py <output.h5ad>
"""
import sys

import anndata as ad
import numpy as np
import pandas as pd
import scipy.sparse as sp

N_GENES, N_CELLS, N_EMPTY = 300, 200, 2800


def main(path):
    rng = np.random.default_rng(42)
    ambient = rng.dirichlet(np.ones(N_GENES))
    profiles = [rng.dirichlet(np.full(N_GENES, 0.3)) for _ in range(3)]
    rows = []
    for i in range(N_CELLS):
        p = 0.9 * profiles[i % 3] + 0.1 * ambient
        rows.append(rng.multinomial(int(rng.integers(1500, 3000)), p))
    for _ in range(N_EMPTY):
        rows.append(rng.multinomial(int(rng.integers(5, 60)), ambient))
    X = sp.csr_matrix(np.vstack(rows).astype(np.float32))
    obs = pd.DataFrame(index=[f"BC{i:05d}-1" for i in range(X.shape[0])])
    var = pd.DataFrame({"gene_ids": [f"ENSG{i:011d}" for i in range(N_GENES)],
                        "feature_types": "Gene Expression"},
                       index=[f"GENE{i}" for i in range(N_GENES)])
    ad.AnnData(X=X, obs=obs, var=var).write_h5ad(path)
    print(f"wrote {path}: {X.shape[0]} droplets ({N_CELLS} cells) x {X.shape[1]} genes")


if __name__ == "__main__":
    main(sys.argv[1])
