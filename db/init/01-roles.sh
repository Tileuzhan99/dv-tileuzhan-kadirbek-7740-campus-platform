#!/usr/bin/env bash
# Runs once, on the first start of an empty PostgreSQL data directory
# (/docker-entrypoint-initdb.d). Creates the three roles of the project.
#
#   admin  - owns the database and all tables (DDL, migrations)
#   app_rw - the app: only SELECT/INSERT/UPDATE/DELETE on the app's tables
#   app_ro - reporting / Grafana: only SELECT
#
# Passwords come from files mounted from Kubernetes Secrets (synced from GCP
# Secret Manager), never from this file. The server runs with passwordcheck
# (min length 15, variant), so a weak password makes this script fail.
set -euo pipefail

read_secret() {
  # $1 = variable name; reads $1 or the file named in ${1}_FILE
  local name="$1" file_var="${1}_FILE"
  if [[ -n "${!file_var:-}" ]]; then
    tr -d '\r\n' < "${!file_var}"
  elif [[ -n "${!name:-}" ]]; then
    printf '%s' "${!name}"
  else
    echo "01-roles.sh: ${name} or ${name}_FILE must be set" >&2
    exit 1
  fi
}

ADMIN_PW="$(read_secret DB_ADMIN_PASSWORD)"
RW_PW="$(read_secret DB_APP_RW_PASSWORD)"
RO_PW="$(read_secret DB_APP_RO_PASSWORD)"
DB="${POSTGRES_DB:?POSTGRES_DB must be set}"

psql -v ON_ERROR_STOP=1 --username "${POSTGRES_USER}" --dbname "${DB}" \
  -v db="${DB}" -v admin_pw="${ADMIN_PW}" -v rw_pw="${RW_PW}" -v ro_pw="${RO_PW}" <<'SQL'
SET password_encryption = 'scram-sha-256';

CREATE ROLE admin  LOGIN PASSWORD :'admin_pw' CONNECTION LIMIT 5;
CREATE ROLE app_rw LOGIN PASSWORD :'rw_pw'    CONNECTION LIMIT 50;
CREATE ROLE app_ro LOGIN PASSWORD :'ro_pw'    CONNECTION LIMIT 10;

-- admin owns the database, so it owns the public schema (pg_database_owner)
-- and every table it creates. app_rw does not own tables, so it can't DROP them.
ALTER DATABASE :"db" OWNER TO admin;
REVOKE ALL ON DATABASE :"db" FROM PUBLIC;
GRANT CONNECT ON DATABASE :"db" TO app_rw, app_ro;

REVOKE CREATE ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO app_rw, app_ro;

-- postgres_exporter connects as app_ro: read-only server statistics
GRANT pg_monitor TO app_ro;

-- Tables and sequences admin creates later get the right grants automatically.
ALTER DEFAULT PRIVILEGES FOR ROLE admin IN SCHEMA public
  GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO app_rw;
ALTER DEFAULT PRIVILEGES FOR ROLE admin IN SCHEMA public
  GRANT USAGE, SELECT ON SEQUENCES TO app_rw;
ALTER DEFAULT PRIVILEGES FOR ROLE admin IN SCHEMA public
  GRANT SELECT ON TABLES TO app_ro;
SQL

echo "01-roles.sh: roles admin, app_rw, app_ro created"
