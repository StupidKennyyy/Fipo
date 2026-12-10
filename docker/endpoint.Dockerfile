ARG BASE_IMAGE
FROM ${BASE_IMAGE}
ARG VARIANT
RUN set -eux; case "$VARIANT" in \
  deb) apt-get update; DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends openssh-server python3 sudo openssl passwd iputils-ping ca-certificates; rm -rf /var/lib/apt/lists/* ;; \
  rpm) dnf -y install openssh-server python3 sudo openssl shadow-utils iputils ca-certificates; dnf clean all ;; \
  apk) apk add --no-cache openssh-server python3 sudo openssl shadow ca-certificates ;; \
  *) exit 2 ;; esac; \
  useradd -m -s /bin/sh fleet; \
  mkdir -p /run/sshd /var/lib/fleet-ssh; \
  printf 'fleet ALL=(ALL) NOPASSWD: ALL\n' > /etc/sudoers.d/90-fleet; \
  chmod 0440 /etc/sudoers.d/90-fleet; visudo -cf /etc/sudoers
COPY docker/endpoint-start.sh /usr/local/bin/endpoint-start
COPY docker/sshd_config /etc/ssh/sshd_config
ENTRYPOINT ["/bin/sh", "/usr/local/bin/endpoint-start"]
