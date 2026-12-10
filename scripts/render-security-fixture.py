"""Render fictional security readings through the live audit template, separately."""
from datetime import datetime, timezone
import json
from pathlib import Path
import tempfile
import yaml
from jinja2 import Environment

plays = yaml.safe_load(Path("/project/playbooks/05_security_audit.yml").read_text())
task = next(t for play in plays for t in play["tasks"] if t.get("name") == "Render HTML report")
template = task["ansible.builtin.copy"]["content"]
fixed_hash = {"/etc/ssh/sshd_config": "fixture-baseline"}
rows = {
    "demo-camera": {"hashes": fixed_hash, "accounts": ["fixture-account"], "processes": [], "ports": [22]},
    "demo-server": {"hashes": fixed_hash, "accounts": [], "processes": [{"name": "fixture-process", "pid": 42}], "ports": [22]},
    "demo-kiosk": {"hashes": fixed_hash, "accounts": [], "processes": [], "ports": [22, 49152]},
    "demo-file": {"hashes": {"/etc/ssh/sshd_config": "fixture-changed"}, "accounts": [], "processes": [], "ports": [22]},
}
env = Environment(autoescape=True)
env.filters.update(difference=lambda a, b: list(set(a) - set(b)), from_json=json.loads)
env.globals.update(
    now=lambda utc, fmt: datetime.now(timezone.utc).strftime(fmt),
    lookup=lambda *args, **kwargs: json.dumps(fixed_hash),
)
report = env.from_string(template).render(
    groups={"managed": list(rows)}, hostvars={n: {"report": r} for n, r in rows.items()}, state="fixture")
assert report.count('class="alert"') == 4, "Expected four highlighted fictional alerts"
assert all(f in report for f in ("fixture-account", "fixture-process", "49152", "/etc/ssh/sshd_config"))
report = report.replace("<title>Fipo turvaseire</title>", "<title>Fipo: sünteetiline harjutus</title>")
report = report.replace("<h1>Fipo turvaseire</h1>",
                        "<h1>SÜNTEETILINE HARJUTUS: need ei ole päris intsidendid</h1>")
root = Path("/var/www/html")
with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=root, delete=False) as f:
    f.write(report)
    temp = Path(f.name)
temp.chmod(0o644)
temp.replace(root / "security-drill.html")
print("4/4 synthetic alert fields highlighted; live security.html untouched.")
