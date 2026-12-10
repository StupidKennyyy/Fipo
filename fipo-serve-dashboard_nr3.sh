#!/usr/bin/env bash
# Serve the already-generated Fipo CMDB without recreating the controller.
set -euo pipefail

[[ -f docker-compose.yml && -f docker/controller.Dockerfile && -f docker/controller-start.sh ]] ||
  { echo 'Run from your fipo-projekt folder.' >&2; exit 1; }

d=(docker)
if ! docker info >/dev/null 2>&1; then
  sudo -v
  d=(sudo -n docker)
fi
controller=("${d[@]}" compose exec -T hq-controller)
live=$("${d[@]}" inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' hq-controller)
[[ "$live" == fipo ]] || { echo "Controller is not part of Fipo; no changes made." >&2; exit 1; }
mount=$("${d[@]}" inspect -f '{{range .Mounts}}{{if eq .Destination "/project"}}{{.Source}}{{end}}{{end}}' hq-controller)
[[ "$mount" == "$(pwd -P)" ]] ||
  { printf 'Run from the controller project folder: %s\n' "$mount" >&2; exit 1; }
mapping=$("${d[@]}" port hq-controller 80/tcp)
[[ "$mapping" == '127.0.0.1:8080' ]] ||
  { printf 'Expected a localhost-only mapping, found %s; no changes made.\n' "$mapping" >&2; exit 1; }

"${controller[@]}" test -s /var/www/html/index.html ||
  { echo 'The controller has no generated index.html; run fipo-dashboard-setup.sh first.' >&2; exit 1; }
subnets=$("${d[@]}" network inspect -f '{{range .IPAM.Config}}{{println .Subnet}}{{end}}' fipo_dmz_iot)
python3 - "$subnets" <<'PY'
from pathlib import Path
import ipaddress
import re
import sys
denies = [str(ipaddress.ip_network(s)) for s in sys.argv[1].split()]
if not denies:
    raise SystemExit("No subnet recorded for the Fipo IoT network")
conf = """worker_processes 1;
pid /run/nginx.pid;
events { worker_connections 128; }
http {
    include /etc/nginx/mime.types;
    server {
        listen 80;
        server_tokens off;
        root /var/www/html;
        index index.html;
""" + "".join(f"        deny {cidr};\n" for cidr in denies) + """        location / {
            try_files $uri $uri/ =404;
        }
    }
}
"""
cron = """SHELL=/bin/sh
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
*/2 * * * * root cd /project && /usr/bin/flock -n /run/fipo-cmdb.lock /usr/bin/ansible-playbook playbooks/02_generate_cmdb.yml >> /var/log/fipo-cmdb.log 2>&1
"""
p = Path("docker/controller.Dockerfile")
s = Path("docker/controller-start.sh")
df = p.read_text()
entry = s.read_text()
entry, count = re.subn(
    r"(?m)^exec\s+(?:(?:/usr/sbin/)?nginx\b[^\n]*|sleep\s+infinity)\s*$",
    "exec /usr/sbin/nginx -g 'daemon off;'",
    entry,
)
if count != 1:
    raise SystemExit("Unexpected controller startup file; stopped without changing it.")
if not re.search(r"(?m)^\s*(?:/usr/sbin/)?cron\b", entry):
    entry = entry.replace("exec /usr/sbin/nginx", "/usr/sbin/cron\nexec /usr/sbin/nginx", 1)
patch = (
    "RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends nginx cron && rm -rf /var/lib/apt/lists/*\n"
    "COPY docker/fipo-nginx.conf /etc/nginx/nginx.conf\n"
    "COPY docker/fipo-cmdb.cron /etc/cron.d/fipo-cmdb\n"
    "RUN chmod 0644 /etc/cron.d/fipo-cmdb\n"
)
if patch not in df:
    if df.count("WORKDIR /project") != 1:
        raise SystemExit("Unexpected controller Dockerfile; stopped without changing it.")
    df = df.replace("WORKDIR /project", patch + "WORKDIR /project", 1)
for f, text in ((p, df), (s, entry),
                (Path("docker/fipo-nginx.conf"), conf), (Path("docker/fipo-cmdb.cron"), cron)):
    f.write_text(text.rstrip() + "\n")
PY

"${controller[@]}" sh -ec '
if ! command -v nginx >/dev/null || ! command -v cron >/dev/null; then
    apt-get -o Acquire::Retries=2 -o Acquire::http::Timeout=15 -o Acquire::https::Timeout=15 update
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends nginx cron
fi
temp=$(mktemp /tmp/fipo-nginx.XXXXXX)
trap "rm -f -- \"\$temp\"" EXIT
cat > "$temp"
nginx -t -c "$temp"
if ! cmp -s "$temp" /etc/nginx/nginx.conf; then
    backup=$(mktemp /etc/nginx/nginx.conf.before-fipo.XXXXXX)
    cp /etc/nginx/nginx.conf "$backup"
    install -m 0644 "$temp" /etc/nginx/nginx.conf
fi
if test -s /run/nginx.pid && kill -0 "$(cat /run/nginx.pid)" 2>/dev/null; then
    nginx -s reload
else
    nginx
fi
install -m 0644 -o root -g root /project/docker/fipo-cmdb.cron /etc/cron.d/fipo-cmdb
if ! test -s /run/crond.pid || ! kill -0 "$(cat /run/crond.pid)" 2>/dev/null; then
    /usr/sbin/cron
fi
' < docker/fipo-nginx.conf

url=http://127.0.0.1:8080/
for delay in 1 1 2 3; do
  if page=$(curl --noproxy '*' -fsS --connect-timeout 4 --max-time 8 "$url" 2>/dev/null); then
    rows=$(printf '%s\n' "$page" | grep -c '<tr><td>' || true)
    if [[ "$page" == *Fipo* && "$rows" == 8 ]]; then
      printf 'Fipo dashboard: 8 rows at %s\n' "$url"
      exit 0
    fi
  fi
  sleep "$delay"
done

echo 'The host request still did not return eight rows. Checking inside the controller:' >&2
"${controller[@]}" python3 -c 'import urllib.request; print(urllib.request.urlopen("http://127.0.0.1/",timeout=5).read().count(b"<tr><td>"), "rows on controller port 80")' || true
curl --noproxy '*' -sS -o /dev/null -w 'Host port 8080 HTTP status: %{http_code}\n' --max-time 8 "$url" || true
exit 1
