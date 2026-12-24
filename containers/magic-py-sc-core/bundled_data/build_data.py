"""Fetch, verify and derive the reference data bundled in a MaGIC Python image.

    python -I build_data.py <sources.tsv> <download dir> <output dir>

sources.tsv lists every file to fetch (tab-separated, header line, '#' comments):
    item  version  licence  file  url  sha256  bytes
Each file is downloaded once to <download dir>/<file> (a file already there is reused only if
its sha256 matches), checked against its sha256 and size, and the build fails on any mismatch.
The derived tables are then written under <output dir>, together with MANIFEST.json, which
lists for every item its version, licence, source URLs with sha256 and bytes, and every file
written with its sha256 and bytes. Derived tables are written reproducibly (sorted rows,
gzip without a time stamp), so the same sources give byte-identical files.

Which derivations run is decided by the items present in sources.tsv; each one is described
in the docstring of its function and in the README of the image.

Standard library only; rdata_reader.py (same folder) reads the R data files.
"""

import collections
import csv
import gzip
import hashlib
import io
import json
import os
import shutil
import sys
import time
import urllib.request
import zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rdata_reader as rr  # noqa: E402

USER_AGENT = "Mozilla/5.0 (compatible; generic-client)"


# ---------------------------------------------------------------------------------------------
# Fetching and checking
# ---------------------------------------------------------------------------------------------
def sha256_of(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for block in iter(lambda: fh.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def read_sources(path):
    with open(path, encoding="utf-8") as fh:
        lines = [l for l in fh if l.strip() and not l.startswith("#")]
    rows = list(csv.DictReader(lines, delimiter="\t"))
    for r in rows:
        r["bytes"] = int(r["bytes"])
    return rows


def fetch(src, dl_dir):
    dest = os.path.join(dl_dir, src["file"])
    if os.path.exists(dest) and sha256_of(dest) == src["sha256"]:
        return dest
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    err = None
    # A failed or truncated transfer is retried; a file whose checksum differs on every attempt
    # fails the build.
    for attempt in range(5):
        try:
            req = urllib.request.Request(src["url"], headers={"User-Agent": USER_AGENT})
            with urllib.request.urlopen(req, timeout=120) as resp, open(dest + ".part", "wb") as out:
                shutil.copyfileobj(resp, out)
            got_sha, got_bytes = sha256_of(dest + ".part"), os.path.getsize(dest + ".part")
            if got_sha == src["sha256"] and got_bytes == src["bytes"]:
                os.replace(dest + ".part", dest)
                return dest
            err = (f"checksum mismatch for {src['file']}: sha256 {got_sha}, {got_bytes} bytes; "
                   f"expected {src['sha256']}, {src['bytes']} bytes")
        except Exception as e:  # retried, then reported
            err = e
        print(f"attempt {attempt + 1} for {src['file']} failed: {err}", flush=True)
        time.sleep(2 + 4 * attempt)
    raise SystemExit(f"download failed: {src['url']}: {err}")


# ---------------------------------------------------------------------------------------------
# Writing
# ---------------------------------------------------------------------------------------------
class Output:
    def __init__(self, root):
        self.root = root
        self.files = collections.defaultdict(list)  # item -> [(relative path, derived)]

    def path(self, rel):
        p = os.path.join(self.root, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        return p

    def copy(self, item, src, rel):
        shutil.copyfile(src, self.path(rel))
        self.files[item].append((rel, False))

    def write_text(self, item, rel, text):
        data = text.encode("utf-8")
        p = self.path(rel)
        if rel.endswith(".gz"):
            with open(p, "wb") as raw:
                with gzip.GzipFile(filename="", mode="wb", fileobj=raw, mtime=0, compresslevel=9) as gz:
                    gz.write(data)
        else:
            with open(p, "wb") as fh:
                fh.write(data)
        self.files[item].append((rel, True))

    def write_tsv(self, item, rel, header, rows):
        buf = io.StringIO()
        w = csv.writer(buf, delimiter="\t", lineterminator="\n", quoting=csv.QUOTE_MINIMAL)
        w.writerow(header)
        for r in rows:
            w.writerow(["" if v is None else v for v in r])
        self.write_text(item, rel, buf.getvalue())
        return len(rows)


def fmt_float(x):
    return "" if x is None else repr(float(x))


# ---------------------------------------------------------------------------------------------
# Derivations: magic-py-sc-core
# ---------------------------------------------------------------------------------------------
def parse_obo_terms(path):
    """CL terms of an OBO file: id -> {name, obsolete, replaced_by}."""
    terms, cur = {}, None
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            line = line.rstrip("\n")
            if line.startswith("["):
                cur = {} if line == "[Term]" else None
                continue
            if cur is None:
                continue
            if line.startswith("id: "):
                cur["id"] = line[4:]
                terms[cur["id"]] = cur
            elif line.startswith("name: "):
                cur["name"] = line[6:]
            elif line == "is_obsolete: true":
                cur["obsolete"] = True
            elif line.startswith("replaced_by: "):
                cur["replaced_by"] = line[13:]
    return terms


def read_crosswalk(path):
    """The data rows of an HRA crosswalk CSV (metadata lines above the header are skipped) and
    its metadata as a dict."""
    with open(path, encoding="utf-8-sig", newline="") as fh:
        rows = list(csv.reader(fh))
    head = next(i for i, r in enumerate(rows) if r and r[0] == "Organ_Level")
    meta = {r[0].rstrip(":"): r[1] for r in rows[:head] if len(r) > 1 and r[0]}
    cols = rows[head]
    data = [dict(zip(cols, r)) for r in rows[head + 1:] if any(c.strip() for c in r)]
    return meta, data


CROSSWALK_TOOLS = {
    "hra_crosswalk_celltypist": "celltypist",
    "hra_crosswalk_azimuth": "azimuth",
    "hra_crosswalk_pan_human_azimuth": "pan_human_azimuth",
    "hra_crosswalk_popv": "popv",
}


def derive_cell_ontology(out, items, files, stats):
    """cell_ontology/cl-basic.obo and the four crosswalks are kept unchanged; from them
    cell_ontology/cl_mapping.tsv.gz is written: one row per crosswalk row, all four tools, with
    the CL name taken from the bundled CL release.

    Rules: no crosswalk overrides another (rows are keyed by tool, organ level and label, so a
    label used by two tools keeps both rows); every row is kept as published; cl_id is the
    crosswalk's CL_ID; cl_name is that term's name in the bundled release; cl_status is 'ok',
    'obsolete' (obsolete in the release), 'not_in_release' (unknown to the release) or
    'no_cl_term' (empty CL_ID: cl_id and cl_name are then empty); label_cl_ids is the number of
    distinct CL IDs the label has across all organ levels of that tool (1 means the label alone
    determines the term)."""
    obo = files["cell_ontology"][0]
    out.copy("cell_ontology", obo, "cell_ontology/cl-basic.obo")
    terms = parse_obo_terms(obo)
    rows = []
    for item, tool in CROSSWALK_TOOLS.items():
        path = files[item][0]
        out.copy(item, path, f"cell_ontology/hra_crosswalks/{os.path.basename(path)}")
        meta, data = read_crosswalk(path)
        version = meta.get("Version number", items[item]["version"])
        per_label = collections.defaultdict(set)
        for r in data:
            if r["CL_ID"].strip():
                per_label[r["Annotation_Label"]].add(r["CL_ID"].strip())
        for r in data:
            cl_id = r["CL_ID"].strip()
            if not cl_id:
                status, name = "no_cl_term", ""
            elif cl_id not in terms:
                status, name = "not_in_release", ""
            elif terms[cl_id].get("obsolete"):
                status, name = "obsolete", terms[cl_id].get("name", "")
            else:
                status, name = "ok", terms[cl_id].get("name", "")
            rows.append([tool, version, r["Organ_Level"], r["Organ_ID"], r["Annotation_Label"],
                         r["Annotation_Label_ID"], cl_id, name, r["CL_Match"], r["CL_Label"],
                         status, len(per_label[r["Annotation_Label"]])])
    rows.sort(key=lambda r: (r[0], r[2], r[4], r[5]))
    n = out.write_tsv("cell_ontology", "cell_ontology/cl_mapping.tsv.gz",
                      ["tool", "crosswalk_version", "organ_level", "organ_id", "label", "label_id",
                       "cl_id", "cl_name", "cl_match", "crosswalk_cl_label", "cl_status",
                       "label_cl_ids"], rows)
    st = collections.Counter(r[10] for r in rows)
    stats["cl_mapping.tsv.gz"] = {
        "rows": n,
        "rows_per_tool": dict(sorted(collections.Counter(r[0] for r in rows).items())),
        "cl_status": dict(sorted(st.items())),
        "labels_with_several_cl_ids": {t: len({r[4] for r in rows if r[0] == t and r[11] > 1})
                                       for t in sorted(set(r[0] for r in rows))},
        "cl_terms_in_release": sum(1 for k in terms if k.startswith("CL:")),
    }


def hcop_mouse_map(path, min_evidence=3, one_to_many=5):
    """human symbol -> sorted mouse symbols supported by at least min_evidence HCOP resources;
    a human symbol with more than one_to_many such mouse symbols maps to nothing. These are
    the defaults of decoupler's translate()."""
    m = collections.defaultdict(set)
    with gzip.open(path, "rt", encoding="utf-8", newline="") as fh:
        for r in csv.DictReader(fh, delimiter="\t"):
            hs, ms = r["human_symbol"], r["mouse_symbol"]
            if hs in ("", "-") or ms in ("", "-"):
                continue
            if len(r["support"].split(",")) >= min_evidence:
                m[hs].add(ms)
    return {k: sorted(v) for k, v in m.items() if len(v) <= one_to_many}


def derive_cell_cycle(out, items, files, stats):
    """cell_cycle/cell_cycle_genes.tsv: Seurat's cc.genes.updated.2019 (S and G2M) for human,
    and for mouse the HCOP orthologues of each human gene, with decoupler's translate() rule
    (orthologues supported by at least 3 HCOP resources; a human gene with more than 5 such
    orthologues is dropped; every remaining orthologue is kept). Columns: species, phase, gene,
    human_gene. Human genes without a mouse orthologue under the rule are listed in
    MANIFEST.json."""
    cc = rr.read_rda(files["seurat_cell_cycle"][0])["cc.genes.updated.2019"]
    lists = dict(zip(rr.names(cc), (v.value for v in cc.value)))
    phases = [("S", lists["s.genes"]), ("G2M", lists["g2m.genes"])]
    mm = hcop_mouse_map(files["hcop_human_mouse"][0])
    rows, unmapped = [], []
    for phase, genes in phases:
        for g in genes:
            rows.append(["human", phase, g, g])
    for phase, genes in phases:
        for g in genes:
            targets = mm.get(g, [])
            if not targets:
                unmapped.append(g)
            for t in targets:
                rows.append(["mouse", phase, t, g])
    n = out.write_tsv("seurat_cell_cycle", "cell_cycle/cell_cycle_genes.tsv",
                      ["species", "phase", "gene", "human_gene"], rows)
    c = collections.Counter((r[0], r[1]) for r in rows)
    stats["cell_cycle_genes.tsv"] = {
        "rows": n, "per_species_phase": {f"{a}:{b}": v for (a, b), v in sorted(c.items())},
        "human_genes_without_mouse_orthologue": unmapped,
        "human_genes_with_several_mouse_orthologues": sorted(
            g for _, gl in phases for g in gl if len(mm.get(g, [])) > 1),
    }


def derive_hcop(out, items, files, stats):
    """orthologues/human_mouse_hcop_fifteen_column.txt.gz: the HCOP table, unchanged."""
    out.copy("hcop_human_mouse", files["hcop_human_mouse"][0],
             "orthologues/human_mouse_hcop_fifteen_column.txt.gz")
    with gzip.open(files["hcop_human_mouse"][0], "rt", encoding="utf-8") as fh:
        stats["human_mouse_hcop_fifteen_column.txt.gz"] = {"rows": sum(1 for _ in fh) - 1}


# ---------------------------------------------------------------------------------------------
# Derivations: magic-py-sc-downstream
# ---------------------------------------------------------------------------------------------
# sha256 of the Apache License 2.0 text as the Apache Software Foundation publishes it
# (https://www.apache.org/licenses/LICENSE-2.0.txt).
APACHE_2_0_SHA256 = "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30"
APACHE_2_0_BYTES = 11358


def apache_licence_text():
    """Path of a copy of the Apache License 2.0 text already installed in this Python
    environment (found by its sha256), so that the text is bundled without a download."""
    root = os.path.join(sys.prefix, "lib")
    for dirpath, _, names in sorted(os.walk(root)):
        for n in sorted(names):
            if n.upper().startswith("LICENSE"):
                p = os.path.join(dirpath, n)
                if os.path.getsize(p) == APACHE_2_0_BYTES and sha256_of(p) == APACHE_2_0_SHA256:
                    return p
    raise SystemExit("no copy of the Apache License 2.0 text found under " + root)


def derive_progeny(out, items, files, stats):
    """progeny/progeny_<species>.tsv.gz: the full PROGENy model (every gene of every pathway,
    nothing filtered), in decoupler's column names: source (pathway), target (gene), weight,
    padj (the model's p.value). decoupler's progeny() keeps rows with padj < 0.05 by default
    (top = all genes); apply that filter at use to get the same network.
    progeny/LICENSE-Apache-2.0.txt: the licence text, which the Apache License asks to give
    with a redistributed copy."""
    lic = apache_licence_text()
    shutil.copyfile(lic, out.path("progeny/LICENSE-Apache-2.0.txt"))
    out.files["progeny_human"].append(("progeny/LICENSE-Apache-2.0.txt", True))
    for item, species in (("progeny_human", "human"), ("progeny_mouse", "mouse")):
        objs = rr.read_rda(files[item][0])
        (name, df), = objs.items()
        rows = [[r["pathway"], r["gene"], fmt_float(r["weight"]), fmt_float(r["p.value"])]
                for r in rr.data_frame_rows(df)]
        rows.sort(key=lambda r: (r[0], r[1]))
        n = out.write_tsv(item, f"progeny/progeny_{species}.tsv.gz",
                          ["source", "target", "weight", "padj"], rows)
        stats[f"progeny_{species}.tsv.gz"] = {
            "rows": n, "pathways": len({r[0] for r in rows}),
            "rows_padj_below_0.05": sum(1 for r in rows if r[3] and float(r[3]) < 0.05),
            "r_object": name}


def derive_collectri(out, items, files, stats):
    """collectri/CollecTRI_regulons.csv: the CollecTRI regulons, unchanged (human symbols)."""
    out.copy("collectri", files["collectri"][0], "collectri/CollecTRI_regulons.csv")
    with open(files["collectri"][0], encoding="utf-8", newline="") as fh:
        stats["CollecTRI_regulons.csv"] = {"rows": sum(1 for _ in csv.reader(fh)) - 1}


HALLMARK_MEMBERS = {"human": "msigdb.2026.1.Hs.H.rds", "mouse": "msigdb.2026.1.Mm.MH.rds"}


def derive_msigdb(out, items, files, stats):
    """msigdb/msigdb_hallmark_<species>.tsv.gz: only the hallmark collections of the MSigDB
    2026.1 archive, H (human) and MH (Mouse MSigDB, mouse), one row per gene set and gene.
    Only these two members are read from the archive; nothing else from it is written. Columns:
    gs_name, gs_id, gene_symbol, ncbi_gene, ensembl_gene. Rows that repeat a (gs_name,
    gene_symbol) pair with other identifiers are all kept, as published."""
    with zipfile.ZipFile(files["msigdb"][0]) as z:
        for species, member in HALLMARK_MEMBERS.items():
            tmp = out.path(f".tmp/{member}")
            with z.open(member) as src, open(tmp, "wb") as dst:
                shutil.copyfileobj(src, dst)
            df = rr.read_rds(tmp)
            os.remove(tmp)
            data = rr.data_frame_rows(df)
            coll = {r["gs_collection"] for r in data}
            want = "H" if species == "human" else "MH"
            if coll != {want}:
                raise SystemExit(f"{member}: collections {coll}, expected only {want}")
            rows = sorted([r["gs_name"], r["gs_id"], r["db_gene_symbol"], r["db_ncbi_gene"],
                           r["db_ensembl_gene"]] for r in data)
            n = out.write_tsv("msigdb", f"msigdb/msigdb_hallmark_{species}.tsv.gz",
                              ["gs_name", "gs_id", "gene_symbol", "ncbi_gene", "ensembl_gene"], rows)
            stats[f"msigdb_hallmark_{species}.tsv.gz"] = {
                "rows": n, "gene_sets": len({r[0] for r in rows}), "collection": want,
                "db_version": sorted({r["db_version"] for r in data})}
    shutil.rmtree(out.path(".tmp"), ignore_errors=True)


def derive_ogrdb(out, items, files, stats):
    """ogrdb/<species>/*.fasta: the AIRR Community germline sets from OGRDB, unchanged, and
    ogrdb/licence.txt (the CC0 statement each set's record carries)."""
    for item in ("ogrdb_human", "ogrdb_mouse"):
        species = item.split("_")[1]
        n = 0
        for path in files[item]:
            base = os.path.basename(path)
            if base == "licence.txt":
                out.copy(item, path, "ogrdb/licence.txt")
                continue
            out.copy(item, path, f"ogrdb/{species}/{base}")
            n += 1
        loci = collections.Counter()
        for path in files[item]:
            if path.endswith("_ungapped.fasta"):
                with open(path, encoding="utf-8") as fh:
                    for line in fh:
                        if line.startswith(">"):
                            loci[line[1:5]] += 1
        stats[f"ogrdb_{species}"] = {"fasta_files": n, "sequences_by_gene_prefix_ungapped":
                                     dict(sorted(loci.items()))}


DERIVATIONS = [
    ("cell_ontology", derive_cell_ontology),
    ("seurat_cell_cycle", derive_cell_cycle),
    ("hcop_human_mouse", derive_hcop),
    ("progeny_human", derive_progeny),
    ("collectri", derive_collectri),
    ("msigdb", derive_msigdb),
    ("ogrdb_human", derive_ogrdb),
]


def main():
    sources_path, dl_dir, out_dir = sys.argv[1:4]
    sources = read_sources(sources_path)
    items, files = collections.OrderedDict(), collections.defaultdict(list)
    for s in sources:
        items.setdefault(s["item"], {"item": s["item"], "version": s["version"],
                                     "licence": s["licence"], "sources": []})
        items[s["item"]]["sources"].append({"url": s["url"], "file": s["file"],
                                            "sha256": s["sha256"], "bytes": s["bytes"]})
        files[s["item"]].append(fetch(s, dl_dir))
        print(f"verified {s['file']} ({s['bytes']} bytes, sha256 {s['sha256']})", flush=True)

    out = Output(out_dir)
    stats = {}
    done = set()
    for key, fn in DERIVATIONS:
        if key in items and fn not in done:
            fn(out, items, files, stats)
            done.add(fn)
            print(f"derived: {fn.__name__}", flush=True)

    for item, entry in items.items():
        entry["files"] = []
        for rel, derived in sorted(out.files.get(item, [])):
            p = os.path.join(out_dir, rel)
            entry["files"].append({"path": rel, "sha256": sha256_of(p),
                                   "bytes": os.path.getsize(p), "derived": derived})
        if not entry["files"]:
            raise SystemExit(f"item {item} wrote no file")
    manifest = {"items": list(items.values()), "tables": stats}
    with open(os.path.join(out_dir, "MANIFEST.json"), "w", encoding="utf-8") as fh:
        json.dump(manifest, fh, indent=1, sort_keys=False)
        fh.write("\n")
    print(json.dumps(stats, indent=1))


if __name__ == "__main__":
    main()
