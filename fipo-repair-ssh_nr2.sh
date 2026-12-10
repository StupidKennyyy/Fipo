#!/usr/bin/env bash
# Repair inventory and pin verified Fipo container keys without restarting Docker.
set -euo pipefail
[[ -f hosts.ini && -f docker-compose.yml ]] ||
  { echo 'Run from your fipo-projekt folder.' >&2; exit 1; }
d=(docker)
if ! docker info >/dev/null 2>&1; then
  sudo -v
  d=(sudo -n docker)
fi

python3 - "${d[@]}" <<'PY'
from pathlib import Path
import base64
import hashlib
import ipaddress
import json
import re
import subprocess
import sys
import tempfile

docker = sys.argv[1:]
def run(*a, data=None, check=True):
    return subprocess.run([*docker, *a], text=True, input=data, capture_output=True,
                          timeout=45, check=check)

def label(node):
    return run("inspect", "-f", '{{index .Config.Labels "com.docker.compose.project"}}', node).stdout.strip()

def networks(node):
    return json.loads(run("inspect", "-f", "{{json .NetworkSettings.Networks}}", node).stdout)

controller = "hq-controller"
if label(controller) != "fipo":
    raise SystemExit("The live controller is not part of Fipo; no changes made.")
mount = run("inspect", "-f", '{{range .Mounts}}{{if eq .Destination "/project"}}{{.Source}}{{end}}{{end}}', controller).stdout.strip()
if not mount or Path(mount).resolve() != Path.cwd().resolve():
    raise SystemExit(f"Run from the controller's project folder: {mount or '(no /project mount)'}")

expected_network = {
    "backup-vault": "mgmt_net",
    "ws-dev-01": "corp_net", "ws-fin-01": "corp_net", "srv-app-01": "corp_net",
    "kiosk-lobby": "dmz_iot", "iot-sensor-1": "dmz_iot", "iot-cam-1": "dmz_iot",
}
shared = networks(controller)
records = []
for node, zone in expected_network.items():
    if label(node) != "fipo":
        raise SystemExit(f"{node} is not part of Fipo; no changes made.")
    net = networks(node)
    matches = [
        k for k, v in net.items()
        if k in shared and k.endswith("_" + zone) and v.get("NetworkID")
        and v["NetworkID"] == shared[k].get("NetworkID")
    ]
    if len(matches) != 1:
        raise SystemExit(f"{node} and the controller do not share the expected {zone} network.")
    ip = str(ipaddress.IPv4Address(net[matches[0]]["IPAddress"]))
    raw = run("exec", node, "cat", "/var/lib/fleet-ssh/ssh_host_ed25519_key.pub").stdout.split()
    if len(raw) < 2 or raw[0] != "ssh-ed25519":
        raise SystemExit(f"No valid ED25519 public key in {node}; no changes made.")
    bits = base64.b64decode(raw[1], validate=True)
    tag = base64.b64encode(hashlib.sha256(bits).digest()).decode().rstrip("=")
    records.append((node, ip, " ".join(raw[:2]), tag))
if len({r[1] for r in records}) != len(records):
    raise SystemExit("Duplicate container addresses; no changes made.")

inventory = Path("hosts.ini")
original = inventory.read_text()
updated = original
for node, ip, _, tag in records:
    pattern = r"(?m)^(\s*" + re.escape(node) + r"[ \t]+[^\n]*?\bansible_host=)(\S+)"
    hit = re.search(pattern, updated)
    if not hit:
        raise SystemExit(f"No hosts.ini entry for {node}; no changes made.")
    print(f"{node}: {hit[2]} -> {ip} (trusted Docker host key SHA256:{tag})", flush=True)
    updated, count = re.subn(pattern, lambda m: m[1]+ip, updated)
    if count != 1:
        raise SystemExit(f"Ambiguous hosts.ini entry for {node}; no changes made.")

inside = r"""
import json, os, shutil, socket, subprocess, sys, tempfile
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor

records = json.load(sys.stdin)
def check(row):
    name, ip, key, tag = row
    try:
        with socket.create_connection((ip, 22), timeout=3) as sock:
            sock.settimeout(3)
            if not sock.recv(256).startswith(b'SSH-'):
                return f'{name} at {ip} did not return an SSH banner'
    except OSError as e:
        return f'{name} at {ip}: {e}'
with ThreadPoolExecutor(max_workers=7) as workers:
    errors = [x for x in workers.map(check, records) if x]
if errors:
    print('Controller still cannot reach verified Fipo addresses:', file=sys.stderr)
    print('\n'.join(errors), file=sys.stderr)
    raise SystemExit(1)

parent = Path('/root/.ssh')
current = parent / 'known_hosts'
with tempfile.TemporaryDirectory(prefix='.fipo-verify-', dir=parent) as work:
    temp = Path(work) / 'known_hosts'
    temp.write_bytes(current.read_bytes() if current.exists() else b'')
    temp.chmod(0o600)
    for _, ip, key, _ in records:
        check = subprocess.run(['ssh-keygen', '-F', ip, '-f', str(temp)], capture_output=True)
        if check.returncode == 0:
            subprocess.run(['ssh-keygen', '-R', ip, '-f', str(temp)], check=True,
                           stdout=subprocess.DEVNULL)
        elif check.returncode != 1:
            raise SystemExit(f'Unable to inspect known_hosts entry for {ip}.')
        base = temp.read_bytes()
        if base and not base.endswith(b'\n'):
            base += b'\n'
        temp.write_bytes(base + f'{ip} {key}\n'.encode())
    if current.exists():
        fd, backup = tempfile.mkstemp(prefix='known_hosts.before-fipo-', dir=parent)
        with os.fdopen(fd, 'wb') as f:
            f.write(current.read_bytes())
        print(f'Previous known_hosts saved as {backup}')
    os.replace(temp, current)
print('Pinned the seven locally verified Fipo public keys; strict checking remains on.')
"""
verified = run("compose", "exec", "-T", controller, "python3", "-c", inside,
               data=json.dumps(records), check=False)
if verified.stdout:
    print(verified.stdout, end="")
if verified.returncode:
    print(verified.stderr, end="", file=sys.stderr)
    raise SystemExit("No inventory changes made. Keep the current containers running.")
if updated != original:
    Path("artifacts").mkdir(exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", prefix="hosts.before-fipo-",
                                     suffix=".ini", dir="artifacts", delete=False) as f:
        f.write(original)
        print(f"Previous inventory saved as {f.name}")
    inventory.write_text(updated)
print("Fipo SSH inventory is synchronized.")
PY

if [[ -f fipo-dashboard-setup.sh ]]; then
  bash fipo-dashboard-setup.sh
else
  "${d[@]}" compose exec -T hq-controller ansible managed -m ansible.builtin.ping
  printf 'Now run bash fipo-dashboard-setup.sh from this folder.\n'
fi
