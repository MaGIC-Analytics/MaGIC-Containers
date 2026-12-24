#!/usr/bin/env python3
"""Write a tiny synthetic genome, GTF and paired FASTQs for a split-pipe run (seed 42).

Usage (inside the image): python3 -I make_synthetic_data.py <out dir>

Everything is random sequence. The barcode read (read 2) follows the chemistry v3 amplicon
layout, which is read from the installed split-pipe (its barcode tables and amplicon
definition), so no vendor sequence is written into this file:
  UMI(10) round-3 barcode, linker, round-2 barcode, linker, round-1 barcode, filler to 86 bases.
Read 1 (74 bases) is a fragment of the sense strand of a transcript. Round-1 barcodes are the
oligo-dT barcodes of the WT_mini v3 set, so the 12 wells A1-A12 each hold cells.

Writes genome.fa, genes.gtf, synth_S1_R1_001.fastq.gz, synth_S1_R2_001.fastq.gz.
About 80 cells and 480,000 read pairs: split-pipe samples at least 100,000 reads of a FASTQ
to check its content and refuses smaller input.
"""
import csv
import gzip
import os
import random
import re
import sys

import splitpipe
from splitpipe import kits

rng = random.Random(42)
out = sys.argv[1]
os.makedirs(out, exist_ok=True)
bcdir = os.path.join(os.path.dirname(splitpipe.__file__), "barcodes")

COMP = str.maketrans("ACGT", "TGCA")


def rc(s):
    return s.translate(COMP)[::-1]


def rseq(n):
    return "".join(rng.choice("ACGT") for _ in range(n))


def read_bc(name, stype=None):
    with open(os.path.join(bcdir, f"bc_data_{name}.csv")) as fh:
        return [r["sequence"] for r in csv.DictReader(fh) if stype is None or r["stype"] == stype]


# Amplicon of chemistry v3: N (UMI), 3, 2 and 1 mark the UMI and the three barcode rounds.
amp = kits.get_chem_amp_seq("v3")
parts = re.fullmatch(r"(N+)(3+)([ACGT]+)(2+)([ACGT]+)(1+)", amp)
if not parts:
    sys.exit(f"unexpected amplicon layout: {amp}")
umi_len, linker_32, linker_21 = len(parts.group(1)), parts.group(3), parts.group(5)

bc1 = read_bc("n38_R1_v3_8", "T")
bc2 = read_bc("v1")
bc3 = read_bc("R3_v3")

# Genome: two chromosomes of 120 kb, 20 two-exon genes each, alternating strands.
genes, gtf, chroms = [], [], {}
for c in ("chr1", "chr2"):
    seq = rseq(120_000)
    pos = 2_000
    for g in range(20):
        gid = f"GENE{c[-1]}{g:02d}"
        strand = "+" if g % 2 == 0 else "-"
        e1, e2 = (pos, pos + 800), (pos + 1_600, pos + 2_400)
        tx = seq[e1[0]:e1[1]] + seq[e2[0]:e2[1]]
        genes.append((gid, strand, tx))
        ga = f'gene_id "{gid}"; gene_name "{gid}"; gene_biotype "protein_coding";'
        ta = ga + f' transcript_id "{gid}T"; transcript_name "{gid}T"; transcript_biotype "protein_coding";'
        gtf.append((c, "gene", e1[0] + 1, e2[1], strand, ga))
        gtf.append((c, "transcript", e1[0] + 1, e2[1], strand, ta))
        for n, (a, b) in enumerate((e1, e2), start=1):
            gtf.append((c, "exon", a + 1, b, strand, ta + f' exon_number "{n}";'))
        pos += 5_000
    chroms[c] = seq

with open(os.path.join(out, "genome.fa"), "w") as fh:
    for c, s in chroms.items():
        fh.write(f">{c}\n" + "\n".join(s[i:i + 60] for i in range(0, len(s), 60)) + "\n")
with open(os.path.join(out, "genes.gtf"), "w") as fh:
    for c, feat, a, b, strand, attrs in gtf:
        fh.write(f"{c}\tsynthetic\t{feat}\t{a}\t{b}\t.\t{strand}\t.\t{attrs}\n")

L1, L2 = 74, 86
cells = set()
while len(cells) < 80:
    cells.add((rng.randrange(len(bc1)), rng.randrange(len(bc2)), rng.randrange(len(bc3))))
n = 0
with gzip.open(os.path.join(out, "synth_S1_R1_001.fastq.gz"), "wt", compresslevel=1) as f1, \
        gzip.open(os.path.join(out, "synth_S1_R2_001.fastq.gz"), "wt", compresslevel=1) as f2:
    for i1, i2, i3 in sorted(cells):
        cell_genes = rng.sample(genes, rng.randint(8, 15))
        for _ in range(rng.randint(5_000, 7_000)):
            gid, strand, tx = rng.choice(cell_genes)
            start = rng.randrange(len(tx) // 2, len(tx) - L1)
            frag = tx[start:start + L1]
            r1 = frag if strand == "+" else rc(frag)
            r2 = (rseq(umi_len) + bc3[i3] + linker_32 + bc2[i2] + linker_21 + bc1[i1] + rseq(L2))[:L2]
            n += 1
            f1.write(f"@SYN:{n} 1:N:0:1\n{r1}\n+\n{'F' * L1}\n")
            f2.write(f"@SYN:{n} 2:N:0:1\n{r2}\n+\n{'F' * L2}\n")
print(f"cells={len(cells)} read_pairs={n} genes={len(genes)}")
