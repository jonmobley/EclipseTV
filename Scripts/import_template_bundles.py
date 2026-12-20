#!/usr/bin/env python3
"""Copies delivered Templates art into the iPhone app and rewrites its catalog.

Usage: Scripts/import_template_bundles.py <folder with one sub-folder per bundle>

Each bundle folder holds `<bundle>_<nn>_<frame>_<shape>.png` files and a
`frames.csv` (file, bundle, display_name, shape, has_words), as the art brief
asks (docs/briefs/2026-12-18-camera-frame-bundles-brief.md). Files are copied
as `tpl_<original name>` because the app bundle is flat. Frames already in the
catalog for a bundle are replaced; its backgrounds and other themes are kept.
"""
import csv
import json
import pathlib
import shutil
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
TEMPLATES = ROOT / "EclipseiPhone" / "EclipseiPhone" / "Templates"
ART, CATALOG = TEMPLATES / "Art", TEMPLATES / "TemplateCatalog.json"
# Theme order in the app; a bundle not listed goes last, named from its folder.
NAMES = {
    "everyday-gradient": "Everyday Gradient",
    "everyday-minimal": "Everyday Minimal",
    "everyday-paper": "Everyday Paper",
    "birthday": "Birthday",
    "live": "Live",
}


def main(source):
    catalog = json.loads(CATALOG.read_text())
    themes = {t["id"]: t for t in catalog["themes"]}
    for folder in sorted(p for p in source.iterdir() if (p / "frames.csv").exists()):
        bundle, rows = folder.name, {}
        with (folder / "frames.csv").open() as handle:
            for row in csv.DictReader(handle):
                stem = row["file"].rsplit("_", 1)[0]  # <bundle>_<nn>_<frame>
                item = rows.setdefault(
                    stem, {"words": row["has_words"] == "true", "display": row["display_name"]}
                )
                item[row["shape"]] = row["file"]
        theme = themes.setdefault(bundle, {"id": bundle, "items": []})
        theme["name"] = NAMES.get(bundle, bundle.replace("-", " ").title())
        for old in [i for i in theme["items"] if i["kind"] == "frame"]:
            for shape in ("landscape", "vertical"):
                (ART / old[shape]).unlink(missing_ok=True)
        frames = []
        for stem in sorted(rows):
            item = rows[stem]
            if "landscape" not in item or "vertical" not in item:
                sys.exit(f"{stem}: needs both a landscape and a vertical file")
            for shape in ("landscape", "vertical"):
                shutil.copyfile(folder / item[shape], ART / f"tpl_{item[shape]}")
            slug = stem.split("_", 2)[2]
            frames.append({
                "id": f"{bundle}.frame.{slug}",
                "kind": "frame",
                "name": item["display"].split(" · ", 1)[-1],
                "frameName": item["display"],
                "landscape": f"tpl_{item['landscape']}",
                "vertical": f"tpl_{item['vertical']}",
                "hasWords": item["words"],
            })
        theme["items"] = frames + [i for i in theme["items"] if i["kind"] != "frame"]
    order = list(NAMES) + sorted(set(themes) - set(NAMES))
    catalog["themes"] = [themes[k] for k in order if k in themes and themes[k]["items"]]
    CATALOG.write_text(json.dumps(catalog, indent=2, ensure_ascii=False) + "\n")
    for theme in catalog["themes"]:
        print(theme["name"], len(theme["items"]), "items")


if __name__ == "__main__":
    main(pathlib.Path(sys.argv[1]))
