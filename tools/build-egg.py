#!/usr/bin/env python3
"""Builds egg-vcod.json from src/install.sh, src/gamedata.sh and src/start.sh."""
import json
from pathlib import Path

root = Path(__file__).resolve().parent.parent
start = (root / "src/start.sh").read_text().rstrip("\n")
gamedata = (root / "src/gamedata.sh").read_text().rstrip("\n")
install = (
    (root / "src/install.sh")
    .read_text()
    .replace("@GAMEDATA@", gamedata)
    .replace("@START_SH@", start)
)
egg_path = root / "egg-vcod.json"
egg = json.loads(egg_path.read_text())
egg["scripts"]["installation"]["script"] = install
egg_path.write_text(json.dumps(egg, indent=4, ensure_ascii=False) + "\n")
print(f"wrote {egg_path.relative_to(root)}")
