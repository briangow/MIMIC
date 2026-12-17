#!/usr/bin/env bash
set -euo pipefail

project=${1:?Usage: bash test/ut/ut_visit_detail_reconciliation.sh BILLING_PROJECT}
repo_root=$(cd "$(dirname "$0")/../.." && pwd)
query_file=$(mktemp)
trap 'rm -f "$query_file"' EXIT

awk '/^-- RUN PRODUCTION SQL HERE$/ { exit } { print }' \
  "$repo_root/test/ut/fixture_visit_detail_reconciliation.sql" > "$query_file"

for table in lk_visit_detail_ed_reconciliation lk_visit_detail_clean; do
  awk -v table="$table" '
    $0 == "CREATE OR REPLACE TABLE @etl_project.@etl_dataset." table " AS" { capture = 1 }
    capture { print }
    capture && /^;$/ { exit }
  ' "$repo_root/etl/etl/lk_vis_part_2.sql" |
    sed -e 's/CREATE OR REPLACE TABLE @etl_project\.@etl_dataset\./CREATE TEMP TABLE /' \
        -e 's/`@etl_project\.@etl_dataset`\.//g' \
        -e 's/@etl_project\.@etl_dataset\.//g' >> "$query_file"
done
awk '
  /^INSERT INTO @etl_project\.@etl_dataset\.lk_visit_detail_clean/ { capture = 1 }
  capture { print }
  capture && /^;$/ { capture = 0 }
' "$repo_root/etl/etl/lk_vis_part_2.sql" |
  sed 's/@etl_project\.@etl_dataset\.//g; s/`@etl_project\.@etl_dataset`\.//g' >> "$query_file"
awk 'seen { print } /^-- RUN PRODUCTION SQL HERE$/ { seen = 1 }' \
  "$repo_root/test/ut/fixture_visit_detail_reconciliation.sql" >> "$query_file"

bq query --project_id="$project" --use_legacy_sql=false --maximum_bytes_billed=10000000000 < "$query_file"
