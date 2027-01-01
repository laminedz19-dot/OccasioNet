#!/usr/bin/env python3
"""Ensure every staged Supabase migration is documented in deployment order."""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
MIGRATIONS = ROOT / "supabase" / "migrations"
DEPLOYMENT_DOC = ROOT / "supabase" / "MIGRATION_DEPLOYMENT.md"

# These files are historical or already recorded in the remote migration
# history described at the top of MIGRATION_DEPLOYMENT.md.
EXCLUDED = {
    "20261231132751_catalog_public_read_policies.sql",
    "20261231132812_tighten_listing_and_profile_rls.sql",
}
migration_files = sorted(
    path.name
    for path in MIGRATIONS.glob("*.sql")
    if not path.name.startswith("20261227") and path.name not in EXCLUDED
)
document = DEPLOYMENT_DOC.read_text(encoding="utf-8")
documented = re.findall(r"`(\d{14}_[a-z0-9_]+\.sql)`", document)

duplicates = sorted({name for name in documented if documented.count(name) > 1})
missing = [name for name in migration_files if name not in documented]
unexpected = [name for name in documented if name not in migration_files]

if duplicates or missing or unexpected or documented != sorted(documented):
    if duplicates:
        print(f"Duplicate migration entries: {duplicates}", file=sys.stderr)
    if missing:
        print(f"Migrations missing from deployment guide: {missing}", file=sys.stderr)
    if unexpected:
        print(f"Unknown migrations in deployment guide: {unexpected}", file=sys.stderr)
    if documented != sorted(documented):
        print("Deployment guide migration order is not chronological.", file=sys.stderr)
    raise SystemExit(1)

print(f"Deployment guide lists all {len(migration_files)} staged migrations in chronological order.")
