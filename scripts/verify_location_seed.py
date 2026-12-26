import json
import re
from pathlib import Path

files = sorted(Path("supabase/migrations").glob("*_locations_part_*.sql"))
assert len(files) == 4, f"expected 4 seed migrations, got {len(files)}"
wilayas = []
for path in files:
    sql = path.read_text(encoding="utf-8")
    match = re.search(r"location_data jsonb := \\$locations\\$(.*?)\\$locations\\$::jsonb", sql, re.S)
    assert match, f"location seed payload missing from {path}"
    wilayas.extend(json.loads(match.group(1)))
assert len(wilayas) == 69, f"expected 69 wilayas, got {len(wilayas)}"
assert sum(len(w["communes"]) for w in wilayas) == 1541
assert len({w["code"] for w in wilayas}) == 69
for wilaya in wilayas:
    assert wilaya["name_fr"] is None
    names = wilaya["communes"]
    assert len(names) == len(set(names)), f"duplicate commune in wilaya {wilaya['code']}"
print("Location seed verified: 69 wilayas / 1541 communes")
