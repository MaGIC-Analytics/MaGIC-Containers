"""Read R data files (.rda/.RData and .rds) with the Python standard library only.

Supports R's XDR serialisation format versions 2 and 3 as written by save() and saveRDS(),
compressed with gzip, bzip2 or xz, or uncompressed. Covers the object types that data tables use:
NULL, symbols, pairlists, logical, integer, double, complex, character, list and raw vectors,
attributes, factors, data frames, references, and the ALTREP forms R writes for compact
sequences, wrapped vectors and deferred strings. Closures, environments with bindings and other
language objects are read structurally but not evaluated.

Usage as a module:
    objs = read_rda(path)          # dict: object name -> RObject
    obj = read_rds(path)           # RObject
    rows = data_frame_rows(obj)    # list of dicts, columns decoded (factors as labels)
"""

import bz2
import gzip
import lzma
import math
import struct

NILSXP, SYMSXP, LISTSXP, CLOSXP, ENVSXP, PROMSXP, LANGSXP = 0, 1, 2, 3, 4, 5, 6
SPECIALSXP, BUILTINSXP, CHARSXP, LGLSXP = 7, 8, 9, 10
INTSXP, REALSXP, CPLXSXP, STRSXP, DOTSXP = 13, 14, 15, 16, 17
VECSXP, EXPRSXP, BCODESXP, EXTPTRSXP, WEAKREFSXP, RAWSXP, S4SXP = 19, 20, 21, 22, 23, 24, 25
REFSXP, NILVALUE_SXP, GLOBALENV_SXP, UNBOUNDVALUE_SXP, MISSINGARG_SXP = 255, 254, 253, 252, 251
BASENAMESPACE_SXP, NAMESPACESXP, PACKAGESXP, PERSISTSXP = 250, 249, 248, 247
EMPTYENV_SXP, BASEENV_SXP, ATTRLANGSXP, ATTRLISTSXP, ALTREP_SXP = 242, 241, 240, 239, 238

NA_INTEGER = -2147483648


class RObject:
    """An R value: its SEXP type, its value (a Python list for vectors) and its attributes."""

    __slots__ = ("rtype", "value", "attrs", "tag")

    def __init__(self, rtype, value=None, attrs=None, tag=None):
        self.rtype = rtype
        self.value = value
        self.attrs = attrs or {}
        self.tag = tag

    def attr(self, name, default=None):
        return self.attrs.get(name, default)

    def classes(self):
        cls = self.attrs.get("class")
        return list(cls.value) if cls is not None else []

    def __repr__(self):
        n = len(self.value) if isinstance(self.value, list) else ""
        return f"RObject(type={self.rtype}, n={n}, attrs={list(self.attrs)})"


class _Stream:
    def __init__(self, data):
        self.data = data
        self.pos = 0

    def read(self, n):
        if self.pos + n > len(self.data):
            raise ValueError("unexpected end of the serialised stream")
        out = self.data[self.pos:self.pos + n]
        self.pos += n
        return out

    def int(self):
        return struct.unpack(">i", self.read(4))[0]

    def ints(self, n):
        return list(struct.unpack(f">{n}i", self.read(4 * n))) if n else []

    def doubles(self, n):
        return list(struct.unpack(f">{n}d", self.read(8 * n))) if n else []


def _decompress(raw):
    if raw[:2] == b"\x1f\x8b":
        return gzip.decompress(raw)
    if raw[:3] == b"BZh":
        return bz2.decompress(raw)
    if raw[:6] == b"\xfd7zXZ\x00":
        return lzma.decompress(raw)
    return raw


class _Reader:
    def __init__(self, data):
        self.s = _Stream(data)
        self.refs = []

    def header(self):
        fmt = self.s.read(2)
        if fmt != b"X\n":
            raise ValueError(f"only the XDR format is supported, found {fmt!r}")
        version = self.s.int()
        self.s.int()  # R version that wrote the file
        self.s.int()  # minimal R version that can read it
        if version == 3:
            n = self.s.int()
            self.s.read(n)  # native encoding name
        elif version != 2:
            raise ValueError(f"unsupported serialisation version {version}")

    def length(self):
        n = self.s.int()
        if n == -1:
            upper, lower = self.s.int(), self.s.int()
            n = (upper << 32) + lower
        return n

    def charsxp(self, flags):
        n = self.s.int()
        if n == -1:
            return None
        raw = self.s.read(n)
        levels = flags >> 12
        # LATIN1_MASK is 1 << 2; UTF8 and ASCII decode as UTF-8; bytes are kept as latin-1.
        if levels & 4:
            return raw.decode("latin-1")
        try:
            return raw.decode("utf-8")
        except UnicodeDecodeError:
            return raw.decode("latin-1")

    def attributes(self, obj):
        for name, val in self.pairlist_to_list(self.item()):
            obj.attrs[name] = val
        return obj

    def pairlist_to_list(self, node):
        out = []
        while node is not None and node.rtype in (LISTSXP, LANGSXP, DOTSXP):
            car, tag = node.value
            out.append((tag.value if isinstance(tag, RObject) and tag.rtype == SYMSXP else None, car))
            node = node.attrs.get("__cdr__")
        return out

    def item(self):
        flags = self.s.int()
        t = flags & 0xFF
        has_attr = bool(flags & (1 << 9))
        has_tag = bool(flags & (1 << 10))

        if t == NILVALUE_SXP:
            return None
        if t in (EMPTYENV_SXP, BASEENV_SXP, GLOBALENV_SXP, UNBOUNDVALUE_SXP, MISSINGARG_SXP,
                 BASENAMESPACE_SXP):
            return RObject(t)
        if t == REFSXP:
            idx = flags >> 8
            if idx == 0:
                idx = self.s.int()
            return self.refs[idx - 1]
        if t in (PERSISTSXP, PACKAGESXP, NAMESPACESXP):
            if self.s.int() != 0:
                raise ValueError("unexpected string vector form")
            n = self.s.int()
            obj = RObject(t, [self.item() for _ in range(n)])
            self.refs.append(obj)
            return obj
        if t == SYMSXP:
            name = self.item()
            obj = RObject(SYMSXP, name.value if isinstance(name, RObject) else name)
            self.refs.append(obj)
            return obj
        if t == ENVSXP:
            obj = RObject(ENVSXP, {})
            self.refs.append(obj)
            self.s.int()  # locked
            enclos, frame, hashtab, attrib = self.item(), self.item(), self.item(), self.item()
            obj.value = {"enclos": enclos, "frame": frame, "hashtab": hashtab}
            if attrib is not None:
                for name, val in self.pairlist_to_list(attrib):
                    obj.attrs[name] = val
            return obj
        if t in (LISTSXP, LANGSXP, CLOSXP, PROMSXP, DOTSXP, ATTRLANGSXP, ATTRLISTSXP):
            obj = RObject(LISTSXP if t in (LISTSXP, ATTRLISTSXP) else
                          LANGSXP if t in (LANGSXP, ATTRLANGSXP) else t)
            attrib = self.item() if (has_attr or t in (ATTRLANGSXP, ATTRLISTSXP)) else None
            tag = self.item() if has_tag else None
            car = self.item()
            cdr = self.item()
            obj.value = (car, tag)
            if attrib is not None:
                for name, val in self.pairlist_to_list(attrib):
                    obj.attrs[name] = val
            obj.attrs["__cdr__"] = cdr
            return obj
        if t == CHARSXP:
            return RObject(CHARSXP, self.charsxp(flags))
        if t in (SPECIALSXP, BUILTINSXP):
            n = self.s.int()
            return RObject(t, self.s.read(n).decode("latin-1"))
        if t == EXTPTRSXP:
            obj = RObject(t)
            self.refs.append(obj)
            obj.value = (self.item(), self.item())
            if has_attr:
                self.attributes(obj)
            return obj
        if t == WEAKREFSXP:
            obj = RObject(t)
            self.refs.append(obj)
            if has_attr:
                self.attributes(obj)
            return obj
        if t == ALTREP_SXP:
            info = self.item()
            state = self.item()
            attr = self.item()
            obj = self.altrep(info, state)
            if attr is not None:
                for name, val in self.pairlist_to_list(attr):
                    obj.attrs[name] = val
            return obj
        if t == S4SXP:
            obj = RObject(t)
            if has_attr:
                self.attributes(obj)
            return obj
        if t == BCODESXP:
            raise ValueError("byte code is not supported")

        # Vectors.
        n = self.length()
        if t == LGLSXP:
            vals = [None if v == NA_INTEGER else bool(v) for v in self.s.ints(n)]
        elif t == INTSXP:
            vals = [None if v == NA_INTEGER else v for v in self.s.ints(n)]
        elif t == REALSXP:
            vals = self.s.doubles(n)
        elif t == CPLXSXP:
            d = self.s.doubles(2 * n)
            vals = [complex(d[2 * i], d[2 * i + 1]) for i in range(n)]
        elif t == STRSXP:
            vals = []
            for _ in range(n):
                f = self.s.int()
                vals.append(self.charsxp(f))
        elif t in (VECSXP, EXPRSXP):
            vals = [self.item() for _ in range(n)]
        elif t == RAWSXP:
            vals = self.s.read(n)
        else:
            raise ValueError(f"unsupported SEXP type {t}")
        obj = RObject(t, vals)
        if has_attr:
            self.attributes(obj)
        return obj

    def altrep(self, info, state):
        parts = self.pairlist_to_list(info)
        cls = parts[0][1].value if parts else None
        if cls in ("compact_intseq", "compact_realseq"):
            n, start, step = state.value[:3]
            n = int(n)
            seq = [start + i * step for i in range(n)]
            if cls == "compact_intseq":
                return RObject(INTSXP, [int(v) for v in seq])
            return RObject(REALSXP, seq)
        if cls and cls.startswith("wrap_"):
            # state is list(<wrapped vector>, <metadata>)
            inner = state.value[0]
            return RObject(inner.rtype, inner.value, dict(inner.attrs))
        if cls == "deferred_string":
            # state is a pairlist whose CAR is the integer or double vector to convert.
            arg = state.value[0] if state.rtype == LISTSXP else state
            vals = []
            for v in arg.value:
                if v is None or (isinstance(v, float) and math.isnan(v)):
                    vals.append(None)
                elif isinstance(v, float) and v.is_integer():
                    vals.append(str(int(v)))
                else:
                    vals.append(str(v) if not isinstance(v, float) else repr(v))
            return RObject(STRSXP, vals)
        raise ValueError(f"unsupported ALTREP class {cls}")


def read_rds(path):
    with open(path, "rb") as fh:
        data = _decompress(fh.read())
    r = _Reader(data)
    r.header()
    return r.item()


def read_rda(path):
    with open(path, "rb") as fh:
        data = _decompress(fh.read())
    if data[:5] not in (b"RDX2\n", b"RDX3\n"):
        raise ValueError(f"{path} is not an R data file (magic {data[:5]!r})")
    r = _Reader(data[5:])
    r.header()
    pl = r.item()
    return {name: obj for name, obj in r.pairlist_to_list(pl)}


def decode_vector(obj):
    """Python values of an atomic vector; a factor gives its labels (None for NA)."""
    if obj is None:
        return []
    if "factor" in obj.classes():
        levels = obj.attr("levels").value
        return [None if v is None else levels[v - 1] for v in obj.value]
    if obj.rtype == REALSXP:
        return [None if math.isnan(v) else v for v in obj.value]
    return list(obj.value)


def names(obj):
    n = obj.attr("names")
    return list(n.value) if n is not None else []


def data_frame_rows(obj):
    """Rows of a data.frame (or of a list of equal-length vectors) as dicts."""
    cols = names(obj)
    vectors = [decode_vector(v) for v in obj.value]
    lengths = {len(v) for v in vectors}
    if len(lengths) > 1:
        raise ValueError(f"columns of different lengths: {sorted(lengths)}")
    n = lengths.pop() if lengths else 0
    return [{c: v[i] for c, v in zip(cols, vectors)} for i in range(n)]
