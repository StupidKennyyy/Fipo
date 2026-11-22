#!/bin/bash
set -e

PLAYBOOK_DIR="/opt/fipo/playbooks"
INVENTORY="/etc/ansible/hosts"
CRON_FILE="/etc/cron.d/fipo-ansible"
SCRIPT="/usr/local/bin/run-playbooks.sh"

echo "Seadistan Fipo Ansible cron job'i..."

# Install cron if missing
if ! command -v cron >/dev/null 2>&1; then
    apt-get update
    apt-get install -y cron
fi

# Create cron job
cat > "$CRON_FILE" <<EOF
*/5 * * * * root $SCRIPT --run >> /var/log/fipo-ansible.log 2>&1
EOF

chmod 0644 "$CRON_FILE"

# Start cron service
service cron start

# Run playbooks only when explicitly requested by cron
if [ "$1" != "--run" ]; then
    echo "Cron seadistatud. Playbookid käivituvad iga 5 minuti järel."
    exit 0
fi

for playbook in \
    "$PLAYBOOK_DIR"/[0-9][0-9]-*.yml \
    "$PLAYBOOK_DIR"/[0-9][0-9]_*.yml; do

    [ -f "$playbook" ] || continue

    echo "===================================="
    echo "Käivitan: $(basename "$playbook")"
    echo "===================================="

    ansible-playbook -i "$INVENTORY" "$playbook"
done

echo "Kõik playbook'id on edukalt käivitatud!"