"""Endpoint-local read-only inventory. Emits digests, never contents."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess

paths = ("/etc/passwd", "/etc/shadow", "/etc/ssh/sshd_config", "/etc/sudoers")
def query(sql):
    result = subprocess.run(["osqueryi", "--json", sql], check=True,
                            capture_output=True, text=True, timeout=15)
    return json.loads(result.stdout.strip() or "[]")

# Read the local account file so separate names sharing UID 0 are not deduplicated.
accounts = sorted(fields[0] for line in Path("/etc/passwd").read_text().splitlines()
                  if len(fields := line.split(":")) >= 3 and fields[2] == "0" and fields[0] != "root")

if shutil.which("osqueryi"):
    rows = query("SELECT path, sha256 FROM hash WHERE path IN (" +
                 ",".join(repr(p) for p in paths) + ");")
    hashes = {p: None for p in paths}
    hashes.update({r["path"]: r.get("sha256") or None for r in rows})
    processes = query("SELECT pid, name FROM processes WHERE on_disk = 0 ORDER BY pid;")
    ports = sorted({int(r["port"]) for r in query(
        "SELECT DISTINCT port FROM listening_ports WHERE port > 0 AND protocol = 6 AND address NOT IN ('127.0.0.11', '::ffff:127.0.0.11');")})
else:
    def digest(path):
        try:
            return hashlib.sha256(Path(path).read_bytes()).hexdigest()
        except (FileNotFoundError, PermissionError):
            return None
    hashes = {path: digest(path) for path in paths}
    processes = []
    for proc in Path("/proc").iterdir():
        if not proc.name.isdecimal():
            continue
        try:
            if str((proc / "exe").readlink()).endswith(" (deleted)"):
                processes.append({"pid": proc.name, "name": (proc / "comm").read_text().strip()})
        except (FileNotFoundError, ProcessLookupError, PermissionError):
            continue
    ports = set()
    for name in ("tcp", "tcp6"):
        path = Path("/proc/net") / name
        if not path.exists():
            continue
        for line in path.read_text().splitlines()[1:]:
            fields = line.split()
            if fields[3] == "0A" and fields[1].split(":", 1)[0] not in ("0B00007F", "0000000000000000FFFF00000B00007F"):
                ports.add(int(fields[1].rsplit(":", 1)[1], 16))
    ports = sorted(ports)
print(json.dumps({"hashes": hashes, "accounts": accounts, "processes": processes, "ports": ports}))
