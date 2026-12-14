"""Comparison side. Uses the original CLI, its own arguments, parsing and disk checks."""
from pathlib import Path
import hashlib
import json
import os
import subprocess
import sys

def require(ok, field):
    if not ok:
        raise ValueError(field)

toolkit = Path(os.environ["CLI_TOOLKIT"])
stock = Path(os.environ["Z8_TEST_ROOT"]) / "Z_8_0311.bin"
out = Path(sys.argv[1])
ref = json.loads(Path(__file__).with_name("reference-values.json").read_bytes())
matrix = ref["smoke"] if sys.argv[2]=="0" else ref["offline_matrix"]
case = matrix if sys.argv[2]=="0" else next(c for c in matrix["cases"] if c["mask"] == int(sys.argv[2]))
ids = case["features"]
version, tag = matrix["version"], matrix["tag"]
identity = version + "." + tag
filename = "Z_8_" + version.replace(".", "") + ".bin"
selection = ["--version", version, "--tag", tag, "--features", *ids]

def call(script, *args):
    p = subprocess.run([sys.executable, "-B", "-E", "-s", "-X", "utf8", str(toolkit/script), *args],
                      cwd=toolkit, capture_output=True, text=True, encoding="utf8", timeout=600)
    require(p.returncode == 0, script + " exit " + str(p.returncode))
    return json.loads(p.stdout)

def digest(path):
    with path.open("rb") as file:
        return hashlib.file_digest(file,"sha256").hexdigest()

src = ref["stock"]["sha256"]
require(stock.stat().st_size == ref["stock"]["bytes"] and digest(stock) == src, "stock")
check = call("patch.py", stock, "--check")
require(check["status"] == "COMPATIBLE" and check["input_sha256"] == src, "check")
build = call("patch.py", stock, "--output", out, "--code-source", "prebuilt", *selection)
require(build["status"] == "BUILT_AND_LOCALLY_VERIFIED" and Path(build["output"]) == out/filename, "build")
verify = call("verify.py", stock, out/filename, *selection)
require(verify["status"] == "PASS", "verify")
require({p.name for p in out.iterdir()} == {filename,"manifest.json","SHA256SUMS.txt"}, "files")
actual = digest(out/filename)
require((out/filename).stat().st_size == ref["stock"]["bytes"] and actual == build["sha256"], "readback")
line = (actual + "  " + filename).encode("ascii")
require((out/"SHA256SUMS.txt").read_bytes() in (line+b"\n",line+b"\r\n"), "sums")
manifest = json.loads((out/"manifest.json").read_bytes())
require(manifest["output_filename"] == filename and manifest["output_bytes"] == ref["stock"]["bytes"], "manifest")
for record in verify, manifest:
    require(record["input_sha256"] == src and record["output_sha256"] == actual, "hashes")
for record in build, verify, manifest:
    require(record["output_identity"] == identity and sorted(record["features"]) == sorted(ids), "selection")
print(json.dumps(dict(features=build["features"],identity=build["output_identity"],sha256=actual,
    bytes=(out/filename).stat().st_size, sums=digest(out/"SHA256SUMS.txt"), manifest=digest(out/"manifest.json"),
    stages=[check["status"],build["status"],verify["status"],"READBACK_OK"])))
