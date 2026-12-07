#!/usr/bin/env bash
# Initializes 3 isolated site databases + 1 keycloak database with least-privilege roles.
set -euo pipefail

create_db_and_role() {
  local db_name="$1"
  local role_name="$2"
  local role_pass="$3"

  if [[ -z "$db_name" || -z "$role_name" || -z "$role_pass" ]]; then
    return 0
  fi

  psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname postgres \
    -v rname="$role_name" -v rpass="$role_pass" -v dname="$db_name" <<'EOSQL'
SELECT format('CREATE ROLE %I LOGIN PASSWORD %L NOSUPERUSER NOCREATEDB NOCREATEROLE', :'rname', :'rpass')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'rname')\gexec

SELECT format('CREATE DATABASE %I OWNER %I', :'dname', :'rname')
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = :'dname')\gexec

REVOKE ALL ON DATABASE :"dname" FROM PUBLIC;
GRANT ALL PRIVILEGES ON DATABASE :"dname" TO :"rname";
EOSQL
}

create_db_and_role "${SITE1_DB_NAME:-staging_db}" "${SITE1_DB_USER:-staging_app}" "${SITE1_DB_PASSWORD:-}"
create_db_and_role "${SITE2_DB_NAME:-prod_site1_db}" "${SITE2_DB_USER:-prod_site1_app}" "${SITE2_DB_PASSWORD:-}"
create_db_and_role "${SITE3_DB_NAME:-prod_site2_db}" "${SITE3_DB_USER:-prod_site2_app}" "${SITE3_DB_PASSWORD:-}"
create_db_and_role "${KC_DB_NAME:-keycloak_db}" "${KC_DB_USER:-kc_app}" "${KC_DB_PASSWORD:-}"
