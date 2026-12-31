#!/usr/bin/env python3
"""Parse every Supabase migration and SQL test with PostgreSQL's parser."""
from pathlib import Path
import sys

from pglast import parse_sql

ROOT = Path(__file__).resolve().parents[1]
SQL_DIRS = (ROOT / "supabase" / "migrations", ROOT / "supabase" / "tests")
files = sorted(path for directory in SQL_DIRS for path in directory.glob("*.sql"))

if not files:
    raise SystemExit("No SQL files found to validate.")

failed = False
for path in files:
    try:
        parse_sql(path.read_text(encoding="utf-8"))
        print(f"OK  {path.relative_to(ROOT)}")
    except Exception as error:  # pglast exposes parser errors from libpg_query
        failed = True
        print(f"FAIL {path.relative_to(ROOT)}: {error}", file=sys.stderr)

if failed:
    raise SystemExit(1)

print(f"Validated PostgreSQL syntax in {len(files)} SQL files.")
