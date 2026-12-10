#!/bin/sh
set -eu
umask 077
mkdir -p /root/.ssh /bootstrap
chmod 700 /root/.ssh
if [ ! -s /root/.ssh/id_ed25519 ]; then
  ssh-keygen -q -t ed25519 -N '' -f /root/.ssh/id_ed25519
fi
# Only the public key goes in the volume shared with endpoints.
ssh-keygen -y -f /root/.ssh/id_ed25519 > /bootstrap/.id_ed25519.pub.tmp
mv /bootstrap/.id_ed25519.pub.tmp /bootstrap/id_ed25519.pub
/usr/sbin/cron
exec /usr/sbin/nginx -g 'daemon off;'
