"""Write or check the `.h5ad` that crosses anndata versions into this image.

The tier images write `.h5ad` files with anndata 0.14 (pandas 3); this image reads them with
anndata 0.12 (pandas 2). `anndata_0.14_crossing.h5ad` beside this script was written by
`write` in ghcr.io/magic-analytics/magic-py-sc-core:1.0.0 (anndata 0.14.0, pandas 3.0.6) with
anndata's default settings. `check` reads a file and compares every value with EXPECTED below;
it never uses the writer's anndata, so the comparison does not depend on either version.

The object holds what a pipeline step hands to popV: nullable strings (pandas `string` dtype,
with a missing value; a column with repeated values, which anndata writes as a categorical, and
one with unique values, which it writes as a nullable string array), pandas 3 default strings
(`str`, also written as a nullable string array), nullable Booleans (with a missing
value), plain Booleans, an unordered categorical with a missing value and an ordered one,
integers and floats in `obs` and `var`; float32 CSR counts in `X`, int32 CSR counts in
`layers["raw_counts"]`, two `obsm` matrices and a nested `uns`. Values are fixed, not random.

Usage:
  python crossing_h5ad.py write <path>   # in the writer image (anndata 0.14)
  python crossing_h5ad.py check <path>   # in this image; exit status 0 when every value is equal
"""

import sys

N_OBS, N_VAR = 8, 6
OBS_NAMES = [f"PRJ042_S01__AAACCTG{i:03d}" for i in range(N_OBS)]
VAR_NAMES = [f"ENSG{i:011d}" for i in range(1, N_VAR + 1)]

# Dense counts; zeros stay implicit in the sparse matrices.
COUNTS = [[(3 * i + 5 * j) % 7 if (i + j) % 3 else 0 for j in range(N_VAR)] for i in range(N_OBS)]

EXPECTED = {
    "obs": {
        # A string column with repeated or missing values is written as a categorical by
        # anndata's default write (strings to categoricals); missing values stay missing.
        "sample_label": (["PRJ042_S01", "PRJ042_S01", None, "PRJ042_S02", "PRJ042_S02",
                          "PRJ042_S02", None, "PRJ042_S01"], "nullable_string_repeated",
                         ["PRJ042_S01", "PRJ042_S02"], False),
        "barcode": ([f"AAACCTG{i:03d}" for i in range(N_OBS)], "string"),
        "is_doublet": ([False, True, None, False, False, True, None, False], "nullable_boolean"),
        "passed_qc": ([True, True, False, True, False, True, True, True], "bool"),
        "cell_type": (["T cell", "B cell", None, "monocyte", "T cell", "B cell", "T cell", None],
                      "categorical", ["B cell", "T cell", "monocyte"], False),
        "qc_level": (["low", "high", "mid", "mid", "low", "high", "high", "low"],
                     "categorical", ["low", "mid", "high"], True),
        "n_counts": ([sum(r) for r in COUNTS], "int"),
        "pct_mito": ([round(0.125 * i, 3) for i in range(N_OBS)], "float"),
    },
    "var": {
        "gene_symbol": ([f"GENE{i}" for i in range(1, N_VAR + 1)], "string"),
        "gene_id": (VAR_NAMES, "string"),
        "highly_variable": ([True, False, True, True, False, False], "bool"),
    },
    "obsm": {
        "X_pca": ([[0.5 * i - 0.25 * k for k in range(3)] for i in range(N_OBS)], "float32"),
        "X_umap": ([[float(i), float(-i) / 4.0] for i in range(N_OBS)], "float64"),
    },
    # A DataFrame in uns is written column by column without that conversion: here a nullable
    # string array and a nullable Boolean array with missing values reach the file as such.
    "uns_table": {
        "note": (["n0", None, "n2", "n3", None, "n5"], "nullable_string"),
        "flag": ([True, None, False, True, False, None], "nullable_boolean"),
    },
    "uns": {"seed": 42, "methods": ["CELLTYPIST", "KNN_SCVI"], "params": {"min_genes": 200,
                                                                        "label": "PRJ042"}},
}


def write(path):
    import anndata as ad
    import numpy as np
    import pandas as pd
    import scipy.sparse as sp

    obs = pd.DataFrame(index=pd.Index(OBS_NAMES, name="cell_id"))
    for col, spec in EXPECTED["obs"].items():
        values, kind = spec[0], spec[1]
        if kind in ("nullable_string", "nullable_string_repeated"):
            obs[col] = pd.array(values, dtype="string")
        elif kind == "nullable_boolean":
            obs[col] = pd.array(values, dtype="boolean")
        elif kind == "categorical":
            obs[col] = pd.Categorical(values, categories=spec[2], ordered=spec[3])
        elif kind == "int":
            obs[col] = np.asarray(values, dtype=np.int64)
        else:
            obs[col] = values
    var = pd.DataFrame({c: s[0] for c, s in EXPECTED["var"].items()}, index=VAR_NAMES)
    counts = np.asarray(COUNTS)
    a = ad.AnnData(X=sp.csr_matrix(counts.astype(np.float32)), obs=obs, var=var)
    a.layers["raw_counts"] = sp.csr_matrix(counts.astype(np.int32))
    for key, (values, dtype) in EXPECTED["obsm"].items():
        a.obsm[key] = np.asarray(values, dtype=dtype)
    a.uns.update(EXPECTED["uns"])
    a.uns["string_table"] = pd.DataFrame(
        {"note": pd.array(EXPECTED["uns_table"]["note"][0], dtype="string"),
         "flag": pd.array(EXPECTED["uns_table"]["flag"][0], dtype="boolean")},
        index=[f"row{i}" for i in range(6)])
    from importlib.metadata import version
    a.uns["writer"] = {"anndata": version("anndata"), "pandas": pd.__version__}
    a.write_h5ad(path)
    print(f"anndata {version('anndata')} (pandas {pd.__version__}) wrote {path}")


def check(path):
    from importlib.metadata import version

    import anndata as ad
    import numpy as np
    import pandas as pd
    import scipy.sparse as sp

    a = ad.read_h5ad(path)
    bad = []

    def plain(series):
        return [None if pd.isna(v) else (v.item() if hasattr(v, "item") else v) for v in series]

    if list(a.obs_names) != OBS_NAMES or list(a.var_names) != VAR_NAMES:
        bad.append("obs_names or var_names differ")
    table = a.uns.get("string_table")
    if not isinstance(table, pd.DataFrame):
        bad.append(f"uns['string_table'] is {type(table).__name__}, not a DataFrame")
        table = pd.DataFrame()
    for frame_name, frame in (("obs", a.obs), ("var", a.var), ("uns_table", table)):
        for col, spec in EXPECTED[frame_name].items():
            values, kind = spec[0], spec[1]
            if col not in frame:
                bad.append(f"{frame_name}[{col}] missing")
                continue
            s = frame[col]
            got = plain(s.astype(object))
            if kind == "float":
                same = np.allclose(np.asarray(got, dtype=float), values)
            else:
                same = got == values
            if not same:
                bad.append(f"{frame_name}[{col}] values {got} != {values}")
            dt = s.dtype
            ok_dtype = {
                "nullable_string": isinstance(dt, pd.StringDtype),
                "string": isinstance(dt, pd.StringDtype) or dt == object,
                "nullable_boolean": isinstance(dt, pd.BooleanDtype),
                "bool": dt == bool,
                "categorical": isinstance(dt, pd.CategoricalDtype),
                "nullable_string_repeated": isinstance(dt, pd.CategoricalDtype),
                "int": pd.api.types.is_integer_dtype(dt),
                "float": pd.api.types.is_float_dtype(dt),
            }[kind]
            if not ok_dtype:
                bad.append(f"{frame_name}[{col}] dtype {dt} is not {kind}")
            if len(spec) == 4 and isinstance(dt, pd.CategoricalDtype):
                if list(dt.categories) != spec[2] or bool(dt.ordered) != spec[3]:
                    bad.append(f"{frame_name}[{col}] categories {list(dt.categories)} "
                               f"ordered {dt.ordered}, expected {spec[2]} ordered {spec[3]}")
    counts = np.asarray(COUNTS)
    if not sp.issparse(a.X) or a.X.format != "csr" or a.X.dtype != np.float32 \
            or not np.array_equal(a.X.toarray(), counts):
        bad.append(f"X differs ({type(a.X).__name__}, {getattr(a.X, 'dtype', None)})")
    rc = a.layers.get("raw_counts") if "raw_counts" in a.layers else None
    if rc is None or not sp.issparse(rc) or rc.format != "csr" or rc.dtype != np.int32 \
            or not np.array_equal(rc.toarray(), counts):
        bad.append(f"layers['raw_counts'] differs ({type(rc).__name__}, {getattr(rc, 'dtype', None)})")
    for key, (values, dtype) in EXPECTED["obsm"].items():
        m = a.obsm.get(key) if key in a.obsm else None
        if m is None or m.dtype != np.dtype(dtype) or not np.array_equal(m, np.asarray(values, dtype=dtype)):
            bad.append(f"obsm[{key}] differs")
    uns = a.uns
    if int(uns.get("seed", -1)) != 42 or list(uns.get("methods", [])) != EXPECTED["uns"]["methods"] \
            or int(uns["params"]["min_genes"]) != 200 or str(uns["params"]["label"]) != "PRJ042":
        bad.append(f"uns differs: {dict(uns)}")
    writer = uns.get("writer", {})
    if bad:
        print("\n".join(bad))
        return 1
    print(f"NOTE: anndata {version('anndata')} (pandas {pd.__version__}) read the file written by "
          f"anndata {writer.get('anndata')} (pandas {writer.get('pandas')}): X, raw_counts, "
          f"{len(EXPECTED['obs'])} obs and {len(EXPECTED['var'])} var columns, "
          f"{len(EXPECTED['obsm'])} obsm matrices, uns and a nullable-string table in uns equal")
    return 0


if __name__ == "__main__":
    mode, target = sys.argv[1], sys.argv[2]
    if mode == "write":
        write(target)
    elif mode == "check":
        sys.exit(check(target))
    else:
        sys.exit(f"unknown mode {mode}")
