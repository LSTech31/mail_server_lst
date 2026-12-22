FROM debian:bookworm-slim

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    dovecot-core \
    dovecot-imapd \
    dovecot-lmtpd \
    dovecot-pgsql \
    ca-certificates \
    gettext-base \
    tzdata \
    && rm -rf /var/lib/apt/lists/*

# User virtual mail (uid/gid 5000 sesuai setup VPS)
RUN groupadd -g 5000 vmail && \
    useradd -g vmail -u 5000 -d /var/vmail -s /usr/sbin/nologin -M vmail && \
    mkdir -p /var/vmail /var/spool/postfix/private && \
    chown vmail:vmail /var/vmail

COPY dovecot.conf /etc/dovecot/dovecot.conf.template
COPY dovecot-sql.conf.ext /etc/dovecot/dovecot-sql.conf.ext.template
COPY entrypoint.sh /usr/local/bin/entrypoint.sh

RUN chmod +x /usr/local/bin/entrypoint.sh

EXPOSE 143 993

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
