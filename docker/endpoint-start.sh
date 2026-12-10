#!/bin/sh
set -eu
umask 077
test -s /bootstrap/id_ed25519.pub
mkdir -p /run/sshd /var/lib/fleet-ssh /home/fleet/.ssh
if [ ! -s /var/lib/fleet-ssh/ssh_host_ed25519_key ]; then
  ssh-keygen -q -t ed25519 -N '' -f /var/lib/fleet-ssh/ssh_host_ed25519_key
fi
# Some sshd builds reject even public keys for a locked Unix account.
# Give this automation account an unknown random password; SSH still forbids passwords.
usermod -p "$(openssl passwd -6 "$(openssl rand -hex 32)")" fleet
cp /bootstrap/id_ed25519.pub /home/fleet/.ssh/authorized_keys
chown -R fleet /home/fleet/.ssh
chmod 700 /home/fleet/.ssh
chmod 600 /home/fleet/.ssh/authorized_keys
/usr/sbin/sshd -t
if [ "${FLEET_ROLE:-}" = sensor ]; then
  (
    while :; do
      printf '%s temperature_c=22.%s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" "$(date -u '+%S')" >> /var/log/sensor.log
      sleep 60
    done
  ) &
fi
exec /usr/sbin/sshd -D -e
