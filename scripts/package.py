"""Create local review artifacts. No remotes, tags, commits or network calls."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import tempfile
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument("--candidate", required=True, help="unique local name, for example rc2")
tag = parser.parse_args().candidate
if not re.fullmatch(r"[A-Za-z0-9][\w.-]{0,50}", tag):
    parser.error("Invalid local name")
version = plistlib.loads((root/"Info.plist").read_bytes())["CFBundleShortVersionString"]
if not re.fullmatch(r"\d+\.\d+\.\d+", version):
    raise SystemExit("Unexpected app version")
stem = "PaperDesk-" + version
out = root / "review" / (version + "-" + tag)
if out.exists():
    raise SystemExit("Choose an unused review directory")
if not (root/".git").exists():
    raise SystemExit("Run in a local Git checkout with the intended source files staged")
subprocess.run(["git", "diff", "--quiet"], cwd=root, check=True)
tree = subprocess.check_output(["git", "write-tree"], cwd=root, text=True).strip()

def pack(target, entries):
    """Stable timestamps, order and POSIX modes. zipfile sets UTF-8 bit 11."""
    with ZipFile(target, "x") as z:
        for name, src in sorted(entries.items()):
            if not src.is_file() or src.is_symlink():
                raise ValueError("Not a regular file: " + name)
            info = ZipInfo(name, (2026, 1, 1, 0, 0, 0))
            info.create_system = 3
            info.external_attr = (0o100755 if src.stat().st_mode & 0o111 else 0o100644) << 16
            z.writestr(info, src.read_bytes(), compress_type=ZIP_DEFLATED, compresslevel=9)
    with ZipFile(target) as z:
        if z.testzip() or len(z.infolist()) != len(entries):
            raise ValueError("Bad ZIP contents")
        for info in z.infolist():
            if not info.filename.isascii() and not (info.flag_bits & 0x800):
                raise ValueError("UTF-8 bit missing")
            if z.read(info) != entries[info.filename].read_bytes():
                raise ValueError(info.filename)

def checksum(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

build = root/"Build"
build.mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(dir=build) as scratch:
    scratch = Path(scratch)
    review = scratch/"review"
    source, artifacts = review/"source", review/"artifacts"
    source.mkdir(parents=True)
    artifacts.mkdir()
    subprocess.run(["git","checkout-index","-a","--prefix="+str(source)+"/"],cwd=root,check=True)
    sources = {}
    for path in source.rglob("*"):
        rel = path.relative_to(source)
        if path.is_symlink() or set(rel.parts) & {".git","Build","dist","node_modules","review","__MACOSX"}:
            raise ValueError("Unexpected source: "+str(rel))
        if path.is_file():
            if path.suffix.lower() in {".pdf",".zip",".xpi",".sqlite",".db",".pem",".key",".toml"} or path.name in {".env","chat.json","reading.json","paper.txt",".DS_Store"}:
                raise ValueError("Unexpected data: "+str(rel))
            sources["PaperDesk/"+rel.as_posix()] = path
    pack(artifacts/(stem+"-source.zip"),sources)

    with ZipFile(artifacts/(stem+"-source.zip")) as z:
        z.extractall(scratch)
        for item in z.infolist():
            (scratch/item.filename).chmod((item.external_attr>>16)&0o777)
    checkout=scratch/"PaperDesk"
    subprocess.run(["./build.sh"],cwd=checkout,check=True)
    dist=checkout/"dist"
    xpi=artifacts/"PaperDesk.xpi"
    shutil.copyfile(dist/xpi.name,xpi)
    manifest=json.loads((source/"Zotero/manifest.json").read_text())
    plugin=manifest["applications"]["zotero"]
    update=json.loads((source/"updates.json").read_text())["addons"][plugin["id"]]["updates"][0]
    if (update["update_hash"]!="sha256:"+checksum(xpi) or update["version"]!=manifest["version"] or
        update["update_link"]!=manifest["homepage_url"]+"/releases/download/v"+version+"/PaperDesk.xpi"):
        raise ValueError("Regenerate updates.json and stage it")
    if (dist/"PaperDesk.app/Contents/Resources/PaperDesk.xpi").read_bytes()!=xpi.read_bytes():
        raise ValueError("App and standalone plugin differ")
    files={p.relative_to(dist).as_posix():p for p in (dist/"PaperDesk.app").rglob("*") if p.is_file()}
    files.update({"使用说明.md":dist/"使用说明.md","LICENSE":source/"LICENSE","PaperDesk.xpi":xpi})
    pack(artifacts/(stem+"-macOS-arm64.zip"),files)
    sums="".join(checksum(p)+"  "+p.name+"\n" for p in sorted(artifacts.iterdir()))
    (artifacts/"SHA256SUMS.txt").write_text(sums,encoding="ascii")
    if tree!=subprocess.check_output(["git","write-tree"],cwd=root,text=True).strip():
        raise ValueError("Git index changed during build")
    out.parent.mkdir(exist_ok=True)
    review.rename(out)
    print("Local tree",tree,"\n",out,"\n",sums)
