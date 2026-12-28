#!/usr/bin/env bash
set -euo pipefail

project=${1:?Usage: bash test/ut/ut_observation_period.sh BILLING_PROJECT}
repo_root=$(cd "$(dirname "$0")/../.." && pwd)
query_file=$(mktemp)
trap 'rm -f "$query_file"' EXIT

# Fail closed if the production script adds or changes a write statement.
awk '
  { sub(/--.*/, ""); sql = sql " " $0 }
  END {
    count = split(sql, statements, ";")
    for (i = 1; i <= count; i++) {
      stmt = statements[i]
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", stmt)
      if (stmt == "") continue
      if (stmt ~ /^CREATE OR REPLACE TABLE @etl_project\.@etl_dataset\.(tmp_observation_period_clean|tmp_observation_period|observation_period)([[:space:]]|\()/) creates++
      else if (stmt ~ /^INSERT INTO @etl_project\.@etl_dataset\.(tmp_observation_period_clean|observation_period)[[:space:]]/) inserts++
      else { print "Unexpected production statement: " substr(stmt, 1, 100) > "/dev/stderr"; exit 1 }
    }
    if (creates != 3 || inserts != 10) { print "Unexpected production statement count" > "/dev/stderr"; exit 1 }
  }
' "$repo_root/etl/etl/cdm_observation_period.sql"

awk '/^-- RUN PRODUCTION SQL HERE$/ { exit } { print }' \
  "$repo_root/test/ut/fixture_observation_period.sql" > "$query_file"
sed -e 's/CREATE OR REPLACE TABLE @etl_project\.@etl_dataset\./CREATE TEMP TABLE _SESSION./' \
    -e 's/`@etl_project\.@etl_dataset`\.obf_id_str/obf_id_str/g' \
    -e 's/@etl_project\.@etl_dataset\./_SESSION./g' \
  "$repo_root/etl/etl/cdm_observation_period.sql" >> "$query_file"
awk 'seen { print } /^-- RUN PRODUCTION SQL HERE$/ { seen = 1 }' \
  "$repo_root/test/ut/fixture_observation_period.sql" >> "$query_file"

bq query --project_id="$project" --use_legacy_sql=false --maximum_bytes_billed=10000000000 < "$query_file"
