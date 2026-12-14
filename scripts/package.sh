#!/usr/bin/env bash
# Builds the delivery package from the committed tree only:
#   package.sh <output.tar.gz>
# Every entry gets the same fixed timestamp and no owner or group name;
# documentation and editor settings are left out. The result is listed and
# scanned before it is accepted. PACKAGE_DENY may hold an extra regular
# expression that must not occur anywhere in the package.
set -euo pipefail

out=${1:?usage: package.sh <output.tar.gz>}
cd "$(git rev-parse --show-toplevel)"

if [ -n "$(git status --porcelain)" ]; then
  echo "working tree has uncommitted changes" >&2
  exit 1
fi

git archive --format=tar HEAD | PACKAGE_OUT="$out" python3 -c '
import gzip, io, os, re, sys, tarfile

FIXED_TIME = 1577836800  # 2020-01-01T00:00:00Z
ALLOWED_DOTFILES = {".dockerignore"}
deny = os.environ.get("PACKAGE_DENY", "")
# Home directory paths; split so this file does not match itself.
patterns = [re.compile(rb"/Use" rb"rs/|/ho" rb"me/[a-z]")]
if deny:
    patterns.append(re.compile(deny.encode(), re.I))

def skipped(name):
    parts = name.rstrip("/").split("/")
    if parts[0] == "docs" or name.lower().endswith((".md", ".mdx")):
        return True
    return any(p.startswith(".") and p not in ALLOWED_DOTFILES for p in parts)

source = tarfile.open(fileobj=sys.stdin.buffer, mode="r|")
raw = io.BytesIO()
target = tarfile.open(fileobj=raw, mode="w", format=tarfile.GNU_FORMAT)
count, problems = 0, []
for member in source:
    if member.name == "pax_global_header" or skipped(member.name):
        continue
    if not (member.isfile() or member.isdir()):
        problems.append("not a plain file: " + member.name)
        continue
    member.mtime = FIXED_TIME
    member.uid = member.gid = 0
    member.uname = member.gname = ""
    member.pax_headers = {}
    data = source.extractfile(member).read() if member.isfile() else b""
    for pattern in patterns:
        if pattern.search(member.name.encode()) or pattern.search(data):
            problems.append("forbidden text in " + member.name)
    target.addfile(member, io.BytesIO(data) if member.isfile() else None)
    count += member.isfile()
target.close()

if problems:
    sys.exit("package rejected:\n  " + "\n  ".join(sorted(set(problems))))

with open(os.environ["PACKAGE_OUT"], "wb") as handle:
    with gzip.GzipFile(filename="", fileobj=handle, mode="wb", mtime=0) as zipped:
        zipped.write(raw.getvalue())
print(f"{count} files packaged")
'
