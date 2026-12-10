"""Run inside iot-sensor-1; checks three fixed lab endpoints, not a scan."""
from socket import create_connection

def reachable(ip):
    try:
        with create_connection((ip, 22), timeout=2):
            return True
    except OSError:
        return False

# Positive control prevents an offline sensor from giving a false pass.
checks = [
    ("kiosk-lobby (same zone)", "172.30.30.31", True),
    ("ws-fin-01 (office)", "172.30.20.22", False),
    ("backup-vault (management)", "172.30.10.20", False),
]
failures = 0
for name, ip, expected in checks:
    actual = reachable(ip)
    ok = expected == actual
    failures += not ok
    print(f"{'PASS' if ok else 'FAIL'}: {name}: {'reachable' if actual else 'blocked'}")
raise SystemExit(bool(failures))
