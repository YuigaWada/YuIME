"""Extract Slack-compatible Unicode shortcodes. No images are needed."""
import json
import sys
from pathlib import Path

records = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
table = {}
for record in records:
    value = "".join(chr(int(code, 16)) for code in record["unified"].split("-"))
    for name in record["short_names"]:
        if name in table and table[name] != value:
            raise ValueError(f"Ambiguous shortcode: {name}")
        table[name] = value

out = Path(sys.argv[2])
tmp = out.with_suffix(".tmp")
tmp.write_text("".join(f"{name}\t{table[name]}\n" for name in sorted(table)), encoding="utf-8")
tmp.replace(out)
