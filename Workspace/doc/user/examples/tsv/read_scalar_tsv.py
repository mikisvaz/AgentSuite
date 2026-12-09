#!/usr/bin/env python3
"""Read ordinary scalar Scout TSVs outside Scout.

Scope: this is a minimal reader for SMALL tables. It covers the marked
header rule, key identity, trailing blank cells, multi-valued (`:double`)
fields, duplicate keys and casts. It does NOT promise streaming
performance, persistence, entity integration, or full coverage of Scout's
TSV semantics — for those use the Workspace tools (tsv_info, tsv_query,
tsv_read) or the Ruby API documented in scout-gear
doc/user/ProcessingTabularData.md.

Usage (from the Workspace checkout root):

    python3 doc/user/examples/tsv/read_scalar_tsv.py [table.tsv ...]

Without arguments the sibling fixtures signatures.tsv and targets.tsv
are read.
"""

import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
DEFAULT_FIXTURES = [HERE / "signatures.tsv", HERE / "targets.tsv"]


def parse_metadata(text):
    """Best-effort parse of one '#:' directive line into a dict.

    Scout separates option pairs with #, e.g.
    '#: :type=:single#:cast=:to_f'; a bare ':key' flag carries no '='.
    Spaces inside values are not separators. This is a small example,
    not a full implementation of IndiferentHash deserialization.
    """
    options = {}
    for token in text.strip().split("#"):
        token = token.lstrip(":")
        if "=" in token:
            key, value = token.split("=", 1)
            value = value.lstrip(":")
            if len(value) >= 2 and value[0] == value[-1] and value[0] in "\'\"":
                value = value[1:-1]
            options[key] = value
        elif token:
            options[token] = True
    return options


def cast_value(value, cast):
    """Apply a Scout-style ':cast=' to ONE non-missing value.

    Unlike Ruby's permissive casts ('up'.to_i == 0), this reader only
    converts values that parse, and keeps everything else as the original
    string. A MISSING value is never converted to a zero.
    """
    if value is None:
        return None
    try:
        if cast == "to_i":
            return int(value)
        if cast == "to_f":
            return float(value)
    except ValueError:
        pass
    return value


def read_scout_tsv(path, sep="\t", sep2="|"):
    """Read a Scout TSV into (header_info, rows, duplicates).

    - The column-name line is the FIRST line starting with '#': the marker
      prefixes the KEY field name only; field names after it carry none.
      '#:' metadata lines are parsed, never treated as the header, and
      never discarded wholesale.
    - The first column is the key: one logical record per key.
    - Trailing blank cells are missing values. A data line shorter than
      the header is padded AT THE END (field alignment is preserved —
      rows are never zipped against a reversed or shifted header); a
      longer line is an error.
    - A ':double' table splits each field on sep2 into a list.
    - Duplicate keys: this reader keeps the LAST occurrence and reports
      the key; Scout's own loading may instead MERGE the rows (tsv_info
      reports both the materialized key count and the physical record
      count). Either way the interpretation changes — do not assume
      row-per-record.
    - ':cast=' is applied to non-missing values only (missing != 0).

    Returns (header_info, rows, duplicates) where header_info is a dict
    with key_field/fields/type/cast metadata, rows maps key ->
    {field: value} in first-seen key order, and duplicates lists keys
    that appeared more than once.
    """
    metadata = {}
    key_field = None
    fields = None
    rows = {}
    order = []
    duplicates = []

    with open(path, encoding="utf-8") as handle:
        for lineno, raw in enumerate(handle, 1):
            line = raw.rstrip("\n")
            if not line.strip():
                continue
            if line.startswith("#:"):
                metadata.update(parse_metadata(line[2:]))
                continue
            if fields is None and line.startswith("#"):
                # Strip exactly ONE leading '#': the marker belongs to the
                # key field name, not to a comment convention.
                names = line[1:].split(sep)
                key_field, fields = names[0], names[1:]
                continue
            if fields is None:
                raise ValueError(
                    f"{path}:{lineno}: data line before any '#' header line"
                )

            cells = line.split(sep)
            if len(cells) < 1 + len(fields):
                # Trailing blank cells may be omitted on disk; pad at the
                # END so each value keeps its named field.
                cells += [""] * (1 + len(fields) - len(cells))
            if len(cells) > 1 + len(fields):
                raise ValueError(
                    f"{path}:{lineno}: {len(cells)} cells for "
                    f"{1 + len(fields)} columns"
                )

            key, values = cells[0], cells[1:]
            table_type = metadata.get("type", ":list").lstrip(":")
            if table_type not in {"single", "list", "double"}:
                raise ValueError(f"Unsupported TSV type {table_type!r}; use # between metadata options and native Scout for flat tables")
            if table_type == "single" and len(fields) != 1:
                raise ValueError("single TSV must declare one value field in this example; reinterpret with native Scout")
            if table_type == "double":
                # A wholly empty cell stays missing; otherwise split into
                # sub-values on sep2.
                values = [None if v == "" else v.split(sep2) for v in values]
            else:
                values = [None if v == "" else v for v in values]

            cast = metadata.get("cast")
            if cast:
                values = [
                    [cast_value(sub, cast) for sub in v]
                    if isinstance(v, list)
                    else cast_value(v, cast)
                    for v in values
                ]

            record = dict(zip(fields, values))
            if key in rows:
                duplicates.append(key)
            else:
                order.append(key)
            rows[key] = record  # last occurrence wins in this reader

    header_info = {
        "key_field": key_field,
        "fields": fields,
        "type": metadata.get("type", ":list").lstrip(":"),
        "cast": metadata.get("cast"),
        "metadata": metadata,
    }
    return header_info, {key: rows[key] for key in order}, duplicates


def fmt(value):
    if value is None:
        return "<missing>"
    if isinstance(value, list):
        return "[" + ", ".join(fmt(v) for v in value) + "]"
    return str(value)


def main(argv):
    files = [Path(a) for a in argv] or DEFAULT_FIXTURES
    for path in files:
        info, rows, duplicates = read_scout_tsv(path)
        print(f"{path.name}: key={info['key_field']} fields={info['fields']} "
              f"type={info['type']}"
              + (f" cast={info['cast']}" if info["cast"] else ""))
        for key, record in rows.items():
            print(f"  {key}:")
            for field, value in record.items():
                print(f"    {field}={fmt(value)}")
        if duplicates:
            print(f"  duplicate keys (kept the last occurrence): "
                  f"{sorted(set(duplicates))}")
        else:
            print("  duplicate keys: none")
        print()

    # Missing vs zero, and casts, on the scalar fixture: the 'empty' row
    # records REAL zeros in Size/Hits while its P-value is missing. A
    # cast must never turn the missing P-value into 0.0.
    info, rows, _ = read_scout_tsv(DEFAULT_FIXTURES[0])
    record = rows["empty"]
    print("missing != zero (signatures.tsv, row 'empty'):")
    print(f"  Size={fmt(record['Size'])} Hits={fmt(record['Hits'])} "
          f"(recorded zeros) vs P-value={fmt(record['P-value'])} (missing)")
    sizes = {k: cast_value(v["Size"], "to_i") for k, v in rows.items()}
    print(f"  per-column cast 'to_i' on Size: {sizes} "
          f"(P-value of 'empty' stays {fmt(rows['empty']['P-value'])})")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
