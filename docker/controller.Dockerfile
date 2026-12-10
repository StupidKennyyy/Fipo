FROM ubuntu:24.04
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ansible-core openssh-client openssl ca-certificates python3 cron && rm -rf /var/lib/apt/lists/*
COPY docker/controller-start.sh /usr/local/bin/controller-start
COPY docker/fipo-security.cron /etc/cron.d/fipo-security
RUN chmod 0644 /etc/cron.d/fipo-security
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends nginx cron && rm -rf /var/lib/apt/lists/*
COPY docker/fipo-nginx.conf /etc/nginx/nginx.conf
COPY docker/fipo-cmdb.cron /etc/cron.d/fipo-cmdb
RUN chmod 0644 /etc/cron.d/fipo-cmdb
WORKDIR /project
ENTRYPOINT ["/bin/sh", "/usr/local/bin/controller-start"]
