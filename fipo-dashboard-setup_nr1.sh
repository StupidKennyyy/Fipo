#!/usr/bin/env bash
# Populate a newly started Fipo deployment. Does not recreate containers.
set -euo pipefail

[[ -f docker-compose.yml && -f hosts.ini && -f playbooks/02_generate_cmdb.yml ]] ||
  { echo 'Run this from your fipo-projekt folder.' >&2; exit 1; }

d=(docker)
if ! docker info >/dev/null 2>&1; then
  sudo -v
  d=(sudo -n docker)
fi
controller=("${d[@]}" compose exec -T hq-controller)
live=$("${d[@]}" inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' hq-controller)
[[ "$live" == fipo ]] || { printf 'The live controller belongs to %s, not fipo; stopped.\n' "$live" >&2; exit 1; }
mount=$("${d[@]}" inspect -f '{{range .Mounts}}{{if eq .Destination "/project"}}{{.Source}}{{end}}{{end}}' hq-controller)
[[ "$mount" == "$(pwd -P)" ]] ||
  { printf 'The controller reads %s, not this folder. Run the script there.\n' "$mount" >&2; exit 1; }

# If a working dashboard already exists, do not change the lab unnecessarily.
url=http://127.0.0.1:8080
tmp=''
cleanup() { if [[ -n "$tmp" ]]; then rm -f -- "$tmp"; fi; }
trap cleanup EXIT
count_rows() {
  local page
  page=$(curl --noproxy '*' -fsS --connect-timeout 4 --max-time 8 "$url/") || return 1
  [[ "$page" == *Fipo* ]] || return 1
  printf '%s\n' "$page" | grep -c '<tr><td>'
}
rows=$(count_rows 2>/dev/null || true)
if [[ "$rows" == 8 ]]; then
  printf 'Fipo dashboard already serves 8 rows at %s/\n' "$url"
  exit 0
fi

install_package() {
  local pkg=$1 sum=$2 dst candidate
  dst="artifacts/$pkg"
  mkdir -p artifacts
  if [[ -e "$dst" ]]; then
    printf '%s  %s\n' "$sum" "$dst" | sha256sum -c -
    return
  fi
  tmp=$(mktemp artifacts/.download.XXXXXX)
  candidate=../cyberfleet-projekt/artifacts/"$pkg"
  if [[ -f "$candidate" ]] && printf '%s  %s\n' "$sum" "$candidate" | sha256sum -c --status; then
    cp -- "$candidate" "$tmp"
  else
    curl -fL --connect-timeout 10 --max-time 150 \
      "https://github.com/osquery/osquery/releases/download/5.24.1/$pkg" -o "$tmp"
  fi
  printf '%s  %s\n' "$sum" "$tmp" | sha256sum -c -
  chmod 0644 "$tmp"
  mv -- "$tmp" "$dst"
  tmp=''
  printf 'Package ready: %s\n' "$dst"
}

# Do not install new profiles if management access is down.
"${controller[@]}" ansible managed -m ansible.builtin.ping
install_package osquery_5.24.1-1.linux_amd64.deb c6a37aec1156712cce0fafeb01a3697a2b73a1863a2b39fc3473b07600aea68d
install_package osquery-5.24.1-1.linux.x86_64.rpm e0ba6a45327a5abdfa42b4ae9f37637af5c4006d588061940668358f80d59244

"${controller[@]}" ansible-playbook playbooks/01_deploy_agents.yml
"${controller[@]}" ansible-playbook playbooks/03_profiles.yml
"${controller[@]}" flock -w 120 /run/fipo-hardening.lock ansible-playbook playbooks/04_hardening.yml
"${controller[@]}" flock -w 120 /run/fipo-cmdb.lock ansible-playbook playbooks/02_generate_cmdb.yml
rows=$(count_rows || true)
if [[ "$rows" != 8 ]]; then
  echo 'Fipo did not return eight rows through host port 8080.' >&2
  "${controller[@]}" grep -c '<tr><td>' /var/www/html/index.html || true
  curl --noproxy '*' -sS -o /dev/null -w 'Local HTTP status: %{http_code}\n' \
    --connect-timeout 4 --max-time 8 "$url/" || true
  exit 1
fi
printf '\nFipo dashboard: 8 rows at %s/\n' "$url"
