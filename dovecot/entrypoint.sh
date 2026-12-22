#!/usr/bin/env bash
set -euo pipefail

mkdir -p /var/vmail /var/spool/postfix/private
chown vmail:vmail /var/vmail || true

envsubst '${TLS_CERT_FILE} ${TLS_KEY_FILE}' \
  < /etc/dovecot/dovecot.conf.template > /etc/dovecot/dovecot.conf

envsubst '${DB_HOST} ${DB_PORT} ${DB_NAME} ${DB_USER} ${DB_PASS}' \
  < /etc/dovecot/dovecot-sql.conf.ext.template > /etc/dovecot/dovecot-sql.conf.ext

chmod 640 /etc/dovecot/dovecot-sql.conf.ext
chown root:dovecot /etc/dovecot/dovecot-sql.conf.ext

exec dovecot -F
