"""Encrypt Fipo lab backups and rehearse a non-destructive finance restore."""
import argparse
import hashlib
import hmac
import ipaddress
import json
import os
from pathlib import Path
import re
import secrets
import shlex
import subprocess
import tarfile
import tempfile
import time

KEYROOT = Path("/root/.ssh/fipo-vault-keys")
VAULT = "/var/lib/fipo-backup"
FIXTURE = "fipo-restore-fixture.txt"
HOSTS = {
    "ws-fin-01": ("finance", "/home/raamatupidaja", "Raamatupidamine_2026"),
    "ws-dev-01": ("developer", "/home/arendaja", "src"),
    "srv-app-01": ("server", "/etc", "fipo-app"),
    "iot-sensor-1": ("sensor", "/var/log", "sensor.log"),
}
OPENSSL = ["openssl", "enc", "-aes-256-cbc", "-pbkdf2", "-iter", "200000", "-md", "sha256"]

def inventory(path):
    targets = {}
    pattern = re.compile(r"^(\S+)\s+.*?\bansible_host=(\S+)")
    for line in path.read_text().splitlines():
        m = pattern.match(line)
        if m and m[1] in {*HOSTS, "backup-vault"}:
            targets[m[1]] = str(ipaddress.IPv4Address(m[2]))
    if set(targets) != {*HOSTS, "backup-vault"}:
        raise ValueError("hosts.ini lacks one or more backup inventory addresses")
    return targets

def remote(target, args, stdin=None, stdout=None, data=None):
    cmd = ["ssh", "-T", "-i", "/root/.ssh/id_ed25519",
           "-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes",
           "-o", "ConnectTimeout=8", f"fleet@{target}", shlex.join(args)]
    return subprocess.run(cmd, check=True, stdin=stdin, stdout=stdout, input=data, timeout=300)

def new_keys(root):
    root.mkdir(mode=0o700, parents=True, exist_ok=True)
    for name in ("passphrase", "auth"):
        path = root / name
        try:
            with path.open("xb") as f:
                f.write(secrets.token_hex(32).encode() + b"\n")
        except FileExistsError:
            pass
    return root / "passphrase", bytes.fromhex((root / "auth").read_text().strip())

def digest_and_mac(ciphertext, auth, header):
    sha = hashlib.sha256()
    mac = hmac.new(auth, header + b"\n", hashlib.sha256)
    with ciphertext.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            sha.update(chunk)
            mac.update(chunk)
    return sha.hexdigest(), mac.hexdigest()

def seal(plain, ciphertext, passphrase, auth, metadata):
    subprocess.run([*OPENSSL, "-pass", f"file:{passphrase}",
                    "-in", str(plain), "-out", str(ciphertext)], check=True)
    header = json.dumps(metadata, sort_keys=True, separators=(",", ":")).encode()
    sha, mac = digest_and_mac(ciphertext, auth, header)
    return json.dumps({"metadata": metadata, "sha256": sha, "hmac_sha256": mac}).encode()

def unseal(ciphertext, plain, passphrase, auth, manifest, sha_sidecar, backup_id):
    envelope = json.loads(manifest)
    metadata = envelope["metadata"]
    if metadata["id"] != backup_id or metadata["source"] != "finance":
        raise ValueError("Unexpected backup id or source in the manifest")
    header = json.dumps(metadata, sort_keys=True, separators=(",", ":")).encode()
    sha, mac = digest_and_mac(ciphertext, auth, header)
    if not hmac.compare_digest(sha, envelope["sha256"]) or not hmac.compare_digest(sha, sha_sidecar.strip()):
        raise ValueError("SHA-256 checksum mismatch")
    if not hmac.compare_digest(mac, envelope["hmac_sha256"]):
        raise ValueError("Backup authentication failed; not decrypting")
    subprocess.run([*OPENSSL, "-d", "-pass", f"file:{passphrase}",
                    "-in", str(ciphertext), "-out", str(plain)], check=True)
    return metadata

def store(target, dest, content):
    with content.open("rb") as f:
        remote(target, ["sudo", "-n", "sh", "-c", 'umask 077; set -C; cat > "$1"', "sh", dest], stdin=f)

def read(target, src, local):
    with local.open("xb") as f:
        remote(target, ["sudo", "-n", "cat", src], stdout=f)

def prepare_missing_demo_sources(targets):
    for name, path, owner, text in [
        ("ws-dev-01", "/home/arendaja/src", "arendaja", b"Fipo synthetic development source.\n"),
        ("srv-app-01", "/etc/fipo-app", "root", b"environment=fipo-lab\n"),
    ]:
        # Seed only if the expected role directory does not exist. Never replace a file.
        remote(targets[name], ["sudo", "-n", "sh", "-c",
                               'if [ ! -e "$1" ]; then install -d -m 0750 -o "$2" "$1"; '
                               'set -C; cat > "$1/fipo-example.txt"; '
                               'chown "$2" "$1/fipo-example.txt"; fi',
                               "sh", path, owner], data=text)

def make_backup(targets, path, passphrase, auth):
    backup_id = time.strftime("%Y%m%dT%H%M%SZ", time.gmtime()) + "-" + secrets.token_hex(4)
    vault_dir = f"{VAULT}/{backup_id}"
    vault = targets["backup-vault"]
    remote(vault, ["sudo", "-n", "install", "-d", "-m", "0700", vault_dir])
    prepare_missing_demo_sources(targets)
    fixture = secrets.token_hex(24).encode() + b"\n"
    finance = targets["ws-fin-01"]
    fixture_dir = "/tmp/fipo-seed-" + backup_id
    remote(finance, ["sudo", "-n", "install", "-d", "-m", "0700", fixture_dir])
    try:
        remote(finance, ["sudo", "-n", "sh", "-c",
                         'umask 077; set -C; cat > "$1"', "sh", f"{fixture_dir}/{FIXTURE}"],
               data=fixture)
        for host, (label, base, leaf) in HOSTS.items():
            plain = path / f"{label}.tar.gz"
            cipher = path / f"{label}.enc"
            manifest = path / f"{label}.json"
            sidecar = path / f"{label}.sha256"
            args = ["sudo", "-n", "tar", "-czf", "-", "-C", base, leaf]
            metadata = {"id": backup_id, "source": label, "version": 1}
            if label == "finance":
                args += ["-C", fixture_dir, FIXTURE]
                metadata["fixture_sha256"] = hashlib.sha256(fixture).hexdigest()
            with plain.open("xb") as f:
                remote(targets[host], args, stdout=f)
            manifest.write_bytes(seal(plain, cipher, passphrase, auth, metadata))
            plain.unlink()
            sidecar.write_text(json.loads(manifest.read_bytes())["sha256"] + "\n")
            for f in (cipher, sidecar, manifest):
                store(vault, f"{vault_dir}/{f.name}", f)
            print(f"BACKED UP {label}: {vault_dir}/{cipher.name}", flush=True)
    finally:
        remote(finance, ["sudo", "-n", "rm", "-f", "--", f"{fixture_dir}/{FIXTURE}"])
        remote(finance, ["sudo", "-n", "rmdir", fixture_dir])
    return backup_id

def restore_drill(targets, path, passphrase, auth, backup_id):
    if not re.fullmatch(r"[0-9]{8}T[0-9]{6}Z-[0-9a-f]{8}", backup_id):
        raise ValueError("Malformed backup id")
    start = time.monotonic()
    stage = path / "restore"
    stage.mkdir(mode=0o700)
    for name in ("finance.enc", "finance.json", "finance.sha256"):
        read(targets["backup-vault"], f"{VAULT}/{backup_id}/{name}", stage / name)
    archive = stage / "finance.tar.gz"
    metadata = unseal(stage / "finance.enc", archive, passphrase, auth,
                      (stage / "finance.json").read_bytes(),
                      (stage / "finance.sha256").read_text(), backup_id)
    # Restore a single named regular file, never extract arbitrary archive paths.
    with tarfile.open(archive, "r:gz") as tar:
        member = tar.getmember(FIXTURE)
        if not member.isfile() or not 1 <= member.size <= 1024:
            raise ValueError("Invalid synthetic fixture")
        with tar.extractfile(member) as f:
            contents = f.read()
    expected = metadata["fixture_sha256"]
    if not hmac.compare_digest(hashlib.sha256(contents).hexdigest(), expected):
        raise ValueError("Restored synthetic file differs from its original")
    finance = targets["ws-fin-01"]
    dest = f"/var/tmp/fipo-restore-{backup_id}-{secrets.token_hex(3)}"
    remote(finance, ["sudo", "-n", "install", "-d", "-m", "0700", "-o", "raamatupidaja", dest])
    remote(finance, ["sudo", "-n", "-u", "raamatupidaja", "sh", "-c",
                     'umask 077; set -C; cat > "$1"', "sh", f"{dest}/{FIXTURE}"], data=contents)
    actual = remote(finance, ["sudo", "-n", "-u", "raamatupidaja", "sha256sum", f"{dest}/{FIXTURE}"],
                    stdout=subprocess.PIPE).stdout.decode().split()[0]
    if not hmac.compare_digest(actual, expected):
        raise ValueError("Finance endpoint checksum mismatch")
    elapsed = time.monotonic() - start
    print(f"RESTORE {backup_id}: SHA-256 and HMAC verified; fixture SHA-256 {actual}")
    print(f"RESTORE LOCATION: ws-fin-01:{dest}/{FIXTURE}")
    print(f"RESTORE TIME: {elapsed:.2f} seconds; five-minute goal {'PASS' if elapsed <= 300 else 'FAIL'}")
    if elapsed > 300:
        raise SystemExit(2)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--inventory", default="/project/hosts.ini", type=Path)
    parser.add_argument("mode", choices=["backup", "drill", "backup-and-drill"])
    parser.add_argument("--backup-id")
    args = parser.parse_args()
    if args.mode == "drill" and not args.backup_id:
        parser.error("--backup-id is required for drill")
    os.umask(0o077)
    targets = inventory(args.inventory)
    if args.mode == "drill" and not all((KEYROOT / name).is_file() for name in ("passphrase", "auth")):
        raise SystemExit("Backup keys are not available; restore stopped.")
    passphrase, auth = new_keys(KEYROOT)
    with tempfile.TemporaryDirectory(prefix="fipo-vault-") as tmp:
        path = Path(tmp)
        backup_id = args.backup_id
        if args.mode in ("backup", "backup-and-drill"):
            backup_id = make_backup(targets, path, passphrase, auth)
        if args.mode in ("drill", "backup-and-drill"):
            restore_drill(targets, path, passphrase, auth, backup_id)

if __name__ == "__main__":
    main()
