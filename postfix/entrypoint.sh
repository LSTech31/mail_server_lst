#!/usr/bin/env bash
set -euo pipefail

# Render template main.cf dan pgsql maps dari environment variables
mkdir -p /etc/postfix/pgsql /var/spool/postfix/private

envsubst '${MAIL_HOSTNAME} ${MAIL_DOMAIN} ${TLS_CERT_FILE} ${TLS_KEY_FILE}' \
  < /etc/postfix/main.cf.template > /etc/postfix/main.cf

for f in domains.cf mailboxes.cf aliases.cf; do
  envsubst '${DB_HOST} ${DB_NAME} ${DB_USER} ${DB_PASS}' \
    < "/etc/postfix/pgsql-templates/${f}" > "/etc/postfix/pgsql/${f}"
  chmod 640 "/etc/postfix/pgsql/${f}"
  chown root:postfix "/etc/postfix/pgsql/${f}"
done

# Konfigurasi relay SMTP keluar (opsional, misalnya Brevo)
if [[ -n "${RELAY_HOST:-}" ]]; then
  postconf -e "relayhost = ${RELAY_HOST}"
  if [[ -n "${RELAY_USER:-}" && -n "${RELAY_PASS:-}" ]]; then
    echo "${RELAY_HOST} ${RELAY_USER}:${RELAY_PASS}" > /etc/postfix/sasl_passwd
    chmod 600 /etc/postfix/sasl_passwd
    postmap /etc/postfix/sasl_passwd
    postconf -e "smtp_sasl_auth_enable = yes"
    postconf -e "smtp_sasl_password_maps = hash:/etc/postfix/sasl_passwd"
    postconf -e "smtp_sasl_security_options = noanonymous"
    postconf -e "smtp_sasl_tls_security_options = noanonymous"
  fi
fi

# Pastikan alias lokal dan permission spool valid
newaliases || true
postfix check

# Log ke stdout agar mudah dibaca via `docker compose logs postfix`
postconf -e "maillog_file = /dev/stdout"

exec postfix start-fg
