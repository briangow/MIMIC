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

cat >> "$query_file" <<'SQL'
CREATE TEMP TABLE lk_visit_clean AS
SELECT subject_id, hadm_id, start_datetime, end_datetime,
    CAST(NULL AS DATE) AS date_id, 'home' AS admission_location, 'home' AS discharge_location
FROM lk_admissions_clean WHERE trace_id != 'a10b';
INSERT INTO lk_visit_detail_clean
SELECT obf_id_str('svc_missing', 32), 1, 1, DATE '2025-01-01', DATETIME '2025-01-01 12:00:00', NULL, 'MED', 'MED', 'services', 'services', 1, 'svc_missing'
UNION ALL SELECT obf_id_str('later_transfer', 32), 1, 1, DATE '2025-01-01', DATETIME '2025-01-01 13:00:00', DATETIME '2025-01-01 14:00:00', 'ward', 'ward', 'transfers', 'transfers', 1, 'later_transfer'
UNION ALL SELECT obf_id_str('svc_invalid', 32), 3, 3, DATE '2025-01-01', DATETIME '2025-01-01 21:00:00', NULL, 'MED', 'MED', 'services', 'services', 3, 'svc_invalid'
UNION ALL SELECT obf_id_str('svc_following', 32), 3, 3, DATE '2025-01-01', DATETIME '2025-01-01 22:00:00', DATETIME '2025-01-01 23:00:00', 'MED', 'MED', 'services', 'services', 3, 'svc_following'
UNION ALL SELECT obf_id_str('svc_late_end', 32), 4, 4, DATE '2025-01-01', DATETIME '2025-01-01 12:00:00', DATETIME '2025-01-01 21:00:00', 'MED', 'MED', 'services', 'services', 4, 'svc_late_end';
SQL
awk '
  $0 == "CREATE OR REPLACE TABLE @etl_project.@etl_dataset.lk_visit_detail_prev_next AS" { capture = 1; found = 1 }
  capture { print }
  capture && /^;$/ { exit }
  END { if (!found) exit 1 }
' "$repo_root/etl/etl/lk_vis_part_2.sql" |
  sed -e 's/CREATE OR REPLACE TABLE @etl_project\.@etl_dataset\./CREATE TEMP TABLE /' \
      -e 's/@etl_project\.@etl_dataset\.//g' >> "$query_file"
cat >> "$query_file" <<'SQL'
ASSERT (SELECT end_datetime = DATETIME '2025-01-01 20:00:00' FROM lk_visit_detail_prev_next WHERE trace_id = 'svc_missing') AS 'Service end is not truncated by a transfer';
ASSERT (SELECT end_datetime = DATETIME '2025-01-01 21:00:00' FROM lk_visit_detail_prev_next WHERE trace_id = 'svc_late_end') AS 'Documented service end is retained';
INSERT INTO lk_visit_detail_prev_next
SELECT * REPLACE (obf_id_str('svc_null_end', 32) AS visit_detail_id, CAST(NULL AS DATETIME) AS end_datetime, 'svc_null_end' AS trace_id)
FROM lk_visit_detail_prev_next WHERE trace_id = 'svc_missing';
INSERT INTO lk_visit_detail_prev_next
SELECT * REPLACE (obf_id_str('null_unit', 32) AS visit_detail_id, CAST(NULL AS STRING) AS unit_id, 'null_unit' AS trace_id)
FROM lk_visit_detail_prev_next WHERE trace_id = 'svc_missing';
CREATE TEMP TABLE person AS SELECT n AS person_id, CAST(n AS STRING) AS person_source_value FROM UNNEST(GENERATE_ARRAY(1, 16)) n;
CREATE TEMP TABLE visit_occurrence AS SELECT n AS visit_occurrence_id FROM UNNEST(GENERATE_ARRAY(1, 16)) n;
ALTER TABLE lk_visit_clean ADD COLUMN visit_occurrence_id INT64;
UPDATE lk_visit_clean SET visit_occurrence_id = hadm_id WHERE TRUE;
CREATE TEMP TABLE person_date_shift_lookup AS SELECT n AS person_id, 0 AS offset_days FROM UNNEST(GENERATE_ARRAY(1, 16)) n;
CREATE TEMP TABLE care_site AS SELECT CAST(NULL AS INT64) AS care_site_id, CAST(NULL AS STRING) AS care_site_source_value FROM UNNEST([]);
CREATE TEMP TABLE lk_visit_concept AS SELECT CAST(NULL AS STRING) AS source_code, CAST(NULL AS INT64) AS source_concept_id, CAST(NULL AS INT64) AS target_concept_id FROM UNNEST([]);
CREATE TEMP TABLE visit_detail AS
SQL
awk '
  /^INSERT INTO @etl_project\.@etl_dataset\.visit_detail$/ { capture = 1; found = 1; next }
  capture { print }
  capture && /^;$/ { exit }
  END { if (!found) exit 1 }
' "$repo_root/etl/etl/cdm_visit_detail.sql" | sed 's/@etl_project\.@etl_dataset\.//g' >> "$query_file"
cat >> "$query_file" <<'SQL'
ASSERT (SELECT COUNT(*) = 0 FROM visit_detail WHERE trace_id = 'svc_invalid') AS 'Negative service detail is excluded from CDM';
ASSERT (SELECT COUNT(*) = 1 FROM lk_visit_detail_prev_next WHERE trace_id = 'svc_invalid') AS 'Excluded service remains in lookup for audit';
ASSERT (SELECT COUNT(*) = 1 FROM visit_detail WHERE trace_id = 'svc_late_end') AS 'Positive service interval extending beyond discharge is retained';
ASSERT (SELECT preceding_visit_detail_id IS NULL FROM visit_detail WHERE trace_id = 'svc_following') AS 'Excluded preceding service does not leave a dangling link';
ASSERT (SELECT COUNT(*) = 1 FROM visit_detail WHERE trace_id = 'svc_null_end' AND visit_end_datetime IS NULL) AS 'Null service end is not filtered';
ASSERT (SELECT COUNT(*) = 1 FROM visit_detail WHERE trace_id = 'null_unit') AS 'Null provenance is not filtered';
SQL

bq query --project_id="$project" --use_legacy_sql=false --maximum_bytes_billed=10000000000 < "$query_file"
