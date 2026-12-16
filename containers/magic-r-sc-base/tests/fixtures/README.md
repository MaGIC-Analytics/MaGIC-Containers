# Test fixture: `mock.h5ad`

A tiny synthetic AnnData file written by Python `anndata` 0.14.0, read by
`tests/checks.sh` (check `read_h5ad_native`) with `anndataR::read_h5ad` to prove that this
image reads `.h5ad` natively, with no Python.

| File | Content |
|---|---|
| `mock.h5ad` | 20 cells x 10 genes (32,320 bytes). `X`: CSR sparse `float32` counts (Poisson, mean 1, 127 non-zeros). `obs`: `cell_type` (categorical, levels `Bcell`, `Myeloid`, `Tcell`) and `n_counts` (`int64`). `var`: `gene_symbol` (string). `obsm`: `X_umap` (20 x 2 `float64`). Cell names `PRJ042_S01_C01` ... `PRJ042_S01_C20`, gene names `GENE01` ... `GENE10`. `uns`, `layers`, `varm`, `obsp`, `varp` are empty. |
| `mock_expected.json` | The values the check compares: dimensions, first cell name, last gene name, every `obs` and `var` value, factor levels, `X` non-zero count and sum, six `X` cells (1-based row and column; four fixed positions and the first two zeros), two `obsm` values and the `anndata` version that wrote the file. |
| `make_mock_h5ad.py` | The generator (fixed seed `numpy.random.default_rng(42)`). |

## Generating command

Run from this directory. The generator ran in `ghcr.io/magic-analytics/magic-py-gpu-base:1.0.0`
(Python 3.13.18, `anndata` 0.14.0, `h5py` 3.16.0, `numpy` 2.5.5, `scipy` 1.17.1, `pandas`
3.1.2), offline and as the calling user, so the files are owned by the caller:

```bash
docker run --rm --network none -u "$(id -u):$(id -g)" -e HOME=/tmp \
  -v "$PWD:/gen:ro" -v "$PWD:/out" --entrypoint /bin/bash \
  ghcr.io/magic-analytics/magic-py-gpu-base:1.0.0 -c 'python -I /gen/make_mock_h5ad.py /out'
```

The output is byte-stable: repeated runs gave the same files.

| File | md5 |
|---|---|
| `mock.h5ad` | `8541e1189d4fd301df55365207de137d` |
| `mock_expected.json` | `cb163a32b245a87ef6886c5c1f676db9` |

## What `anndataR` 1.2.3 reads from it

As `InMemoryAnnData`: every field above. `X` arrives as a `Matrix::dgRMatrix` with the same
values, `obs$cell_type` as a factor with the same levels, `obs$n_counts` as integer, `obsm$X_umap`
as a numeric 20 x 2 matrix with the cell names as row names. The `reticulate` namespace is loaded
(an import of `anndataR`) but Python is never initialised:
`reticulate::py_available(initialize = FALSE)` is `FALSE` after the read.
