"""Write a tiny synthetic 10x-style BAM (CB and UB tags, coordinate-sorted, indexed) and a matching
GENCODE-style GTF for the tidesurf checks.

One gene (SYNTH1, + strand) on a 1 kb contig: exon 1 at 101-200, exon 2 at 401-500 (1-based).
Per cell barcode (three cells): 4 spliced reads (spanning the intron), 3 unspliced reads (inside
the intron) and 2 exonic reads, each with its own UMI. tidesurf in sense orientation therefore
counts, per cell, 6 spliced molecules (spliced and exonic reads) and 3 unspliced ones: 18 and 9 in
all. Seeded (42), so every run writes the same files.

The GTF carries the attributes tidesurf reads (gene_id, gene_name, gene_type, transcript_id,
transcript_name, transcript_type, exon_number, exon_id) in GENCODE's order: exon_number is not
the last attribute of a line.

Usage: python synthetic_bam.py <output_dir>
"""
import os
import random
import sys

import pysam

CELLS = ["AAACCCAAGAAACACT-1", "AAACCCAAGAAACCAT-1", "AAACCCAAGAAACCCA-1"]
EXPECTED = {"spliced": 6 * len(CELLS), "unspliced": 3 * len(CELLS)}


def write_gtf(path):
    tx = ('gene_id "GENE0001"; gene_name "SYNTH1"; transcript_id "TX0001"; '
          'gene_type "protein_coding"; transcript_type "protein_coding"; transcript_name "SYNTH1-201";')
    with open(path, "w") as fh:
        fh.write('chrS\tsynthetic\tgene\t101\t500\t.\t+\t.\t'
                 'gene_id "GENE0001"; gene_name "SYNTH1"; gene_type "protein_coding"; level 2;\n')
        fh.write(f"chrS\tsynthetic\ttranscript\t101\t500\t.\t+\t.\t{tx} level 2;\n")
        fh.write(f'chrS\tsynthetic\texon\t101\t200\t.\t+\t.\t{tx} exon_number 1; exon_id "EX0001"; level 2;\n')
        fh.write(f'chrS\tsynthetic\texon\t401\t500\t.\t+\t.\t{tx} exon_number 2; exon_id "EX0002"; level 2;\n')


def write_bam(path):
    rng = random.Random(42)
    header = {"HD": {"VN": "1.6", "SO": "coordinate"}, "SQ": [{"SN": "chrS", "LN": 1000}]}
    reads, n = [], 0
    for cb in CELLS:
        for kind, count in (("spliced", 4), ("unspliced", 3), ("exonic", 2)):
            for _ in range(count):
                a = pysam.AlignedSegment()
                a.query_name = f"r{n}"
                n += 1
                a.flag = 0
                a.reference_id = 0
                a.mapping_quality = 255
                if kind == "spliced":
                    a.reference_start = rng.randint(150, 165)  # 0-based
                    left = 200 - a.reference_start
                    a.cigarstring = f"{left}M200N{60 - left}M"
                elif kind == "unspliced":
                    a.reference_start = rng.randint(230, 330)
                    a.cigarstring = "60M"
                else:
                    a.reference_start = rng.randint(100, 135)
                    a.cigarstring = "60M"
                a.query_sequence = "A" * 60
                a.query_qualities = pysam.qualitystring_to_array("I" * 60)
                a.set_tags([("CB", cb), ("UB", f"UMI{n:07d}"), ("NH", 1), ("xf", 25)])
                reads.append(a)
    reads.sort(key=lambda r: r.reference_start)
    with pysam.AlignmentFile(path, "wb", header=header) as fh:
        for r in reads:
            fh.write(r)
    pysam.index(path)
    return len(reads)


def main(out):
    os.makedirs(out, exist_ok=True)
    write_gtf(os.path.join(out, "genes.gtf"))
    n = write_bam(os.path.join(out, "possorted_genome_bam.bam"))
    print(f"wrote {out}: {n} reads in {len(CELLS)} cells; expected {EXPECTED}")


if __name__ == "__main__":
    main(sys.argv[1])
