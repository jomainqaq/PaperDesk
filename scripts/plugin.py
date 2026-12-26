"""Build only from the listed files. Use stable timestamps for reproducible XPI checksums."""
import argparse
import hashlib
import json
import plistlib
from pathlib import Path
from zipfile import ZipFile, ZipInfo

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument("--update-index", action="store_true", help="write the manifest for this release")
args = parser.parse_args()
path = root / "dist" / "PaperDesk.xpi"
path.parent.mkdir(exist_ok=True)
manifest = json.loads((root / "Zotero/manifest.json").read_text())
zotero = manifest["applications"]["zotero"]

with ZipFile(path, "w") as bundle:
    for name in ["manifest.json", "bootstrap.js", "icon.png", "LICENSE"]:
        data = (root / ("Zotero" if name != "LICENSE" else "") / name).read_bytes()
        info = ZipInfo(name, (2026, 1, 1, 0, 0, 0))
        info.create_system = 3
        info.external_attr = 0o100644 << 16
        bundle.writestr(info, data)

checksum = "sha256:" + hashlib.sha256(path.read_bytes()).hexdigest()
print("XPI", manifest["version"], checksum)
if args.update_index:
    app_version = plistlib.loads((root / "Info.plist").read_bytes())["CFBundleShortVersionString"]
    release = manifest["homepage_url"] + "/releases/download/v" + app_version + "/" + path.name
    update = dict(version=manifest["version"], update_link=release, update_hash=checksum,
                  applications={"zotero": {k: zotero[k] for k in ("strict_min_version", "strict_max_version")}})
    index = {"addons": {zotero["id"]: {"updates": [update]}}}
    (root / "updates.json").write_text(json.dumps(index, indent=2, ensure_ascii=False) + "\n")
