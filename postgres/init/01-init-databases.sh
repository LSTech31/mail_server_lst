#!/usr/bin/env bash
set -euo pipefail

# Script ini otomatis dijalankan oleh container PostgreSQL HANYA saat volume kosong.
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-SQL
  CREATE USER ${POSTFIXADMIN_DB_USER} WITH PASSWORD '${POSTFIXADMIN_DB_PASS}';
  CREATE DATABASE ${POSTFIXADMIN_DB} OWNER ${POSTFIXADMIN_DB_USER};

  CREATE USER ${MAILUSER_DB_USER} WITH PASSWORD '${MAILUSER_DB_PASS}';

  CREATE USER ${ROUNDCUBE_DB_USER} WITH PASSWORD '${ROUNDCUBE_DB_PASS}';
  CREATE DATABASE ${ROUNDCUBE_DB} OWNER ${ROUNDCUBE_DB_USER};
SQL

# Hak akses awal read-only untuk mailuser pada schema public database postfixadmin.
# (Default privileges memastikan tabel yang nanti dibuat oleh PostfixAdmin tetap bisa dibaca mailuser.)
psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "${POSTFIXADMIN_DB}" <<-SQL
  GRANT CONNECT ON DATABASE ${POSTFIXADMIN_DB} TO ${MAILUSER_DB_USER};
  GRANT USAGE ON SCHEMA public TO ${MAILUSER_DB_USER};
  ALTER DEFAULT PRIVILEGES FOR ROLE ${POSTFIXADMIN_DB_USER} IN SCHEMA public
    GRANT SELECT ON TABLES TO ${MAILUSER_DB_USER};
SQL
