FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    postfix \
    postfix-pgsql \
    libsasl2-modules \
    ca-certificates \
    gettext-base \
    tzdata \
    && rm -rf /var/lib/apt/lists/*

COPY main.cf /etc/postfix/main.cf.template
COPY master.cf /etc/postfix/master.cf
COPY pgsql/ /etc/postfix/pgsql-templates/
COPY entrypoint.sh /usr/local/bin/entrypoint.sh

RUN chmod +x /usr/local/bin/entrypoint.sh

EXPOSE 25 465 587

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
