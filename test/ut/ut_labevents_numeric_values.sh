#!/usr/bin/env bash
set -euo pipefail

project=${1:?Usage: bash test/ut/ut_labevents_numeric_values.sh BILLING_PROJECT}
repo_root=$(cd "$(dirname "$0")/../.." && pwd)
query_file=$(mktemp)
trap 'rm -f "$query_file"' EXIT

cat > "$query_file" <<'SQL'
CREATE TEMP FUNCTION obf_id_str(value STRING, bits INT64) AS (FARM_FINGERPRINT(value));
CREATE TEMP TABLE hadm_ids_to_include AS SELECT 1 AS hadm_id;
CREATE TEMP TABLE labevents AS
SELECT id AS labevent_id, 1 AS subject_id, DATETIME '2025-01-01 10:00:00' AS charttime,
  1 AS hadm_id, 123 AS itemid, 'mg/dL' AS valueuom, value, valuenum,
  CAST(NULL AS STRING) AS flag, CAST(NULL AS FLOAT64) AS ref_range_lower,
  CAST(NULL AS FLOAT64) AS ref_range_upper
FROM UNNEST([
  STRUCT(1 AS id, '___' AS value, 42.5 AS valuenum),
  (2, '.5', 0.5), (3, '7', 8.0), (4, '< 1.2', CAST(NULL AS FLOAT64)),
  (5, ' -0.25 ', CAST(NULL AS FLOAT64)), (6, 'HOLD 24 HOURS', CAST(NULL AS FLOAT64)),
  (7, '20/.', CAST(NULL AS FLOAT64)), (8, CAST(NULL AS STRING), CAST(NULL AS FLOAT64)),
  (9, 'negative', CAST(NULL AS FLOAT64)), (10, '>=.3', 0.3),
  (11, '2.5', CAST(NULL AS FLOAT64)), (12, '1e3', CAST(NULL AS FLOAT64)),
  (13, CAST(NULL AS STRING), 3.5), (14, '  < .25  ', CAST(NULL AS FLOAT64))
]);
CREATE TEMP TABLE src_d_labitems AS SELECT 123 AS itemid;
SQL

awk '
  $0 == "CREATE OR REPLACE TABLE @etl_project.@etl_dataset.src_labevents AS" { capture = 1; found++ }
  capture { print }
  capture && /^;$/ { closed = 1; exit }
  END { if (found != 1 || !closed) exit 1 }
' "$repo_root/etl/staging/st_hosp.sql" |
  sed -e 's/CREATE OR REPLACE TABLE @etl_project\.@etl_dataset\./CREATE TEMP TABLE /' \
      -e 's/@source_project\.@hosp_dataset\.//g' \
      -e 's/@etl_project\.@etl_dataset\.//g' >> "$query_file"

for table in lk_meas_labevents_clean lk_meas_labevents_mapped; do
  if [[ $table == lk_meas_labevents_mapped ]]; then
    cat >> "$query_file" <<'SQL'
CREATE TEMP TABLE lk_meas_d_labitems_concept_dedup AS
SELECT 123 AS itemid, 'MIMIC4' AS source_vocabulary_id, 1 AS source_concept_id,
  'Measurement' AS target_domain_id, 2 AS target_concept_id;
CREATE TEMP TABLE lk_meas_operator_concept AS
SELECT '<' AS source_code, 4172703 AS target_concept_id UNION ALL SELECT '>=', 4171755;
CREATE TEMP TABLE lk_meas_unit_concept AS SELECT 'mg/dL' AS source_code, 1 AS target_concept_id;
CREATE TEMP TABLE lk_meas_labevents_hadm_id AS
SELECT CAST(NULL AS STRING) AS event_trace_id, CAST(NULL AS INT64) AS hadm_id, 1 AS row_num FROM UNNEST([]);
SQL
  fi
  awk -v table="$table" '
    $0 == "CREATE OR REPLACE TABLE @etl_project.@etl_dataset." table " AS" { capture = 1; found++ }
    capture { print }
    capture && /^;$/ { closed = 1; exit }
    END { if (found != 1 || !closed) exit 1 }
  ' "$repo_root/etl/etl/lk_meas_labevents.sql" |
    sed -e 's/CREATE OR REPLACE TABLE @etl_project\.@etl_dataset\./CREATE TEMP TABLE /' \
        -e 's/`@etl_project\.@etl_dataset`\.//g' \
        -e 's/@etl_project\.@etl_dataset\.//g' >> "$query_file"
done

cat >> "$query_file" <<'SQL'
CREATE TEMP TABLE person AS SELECT 1 AS person_id, '1' AS person_source_value;
CREATE TEMP TABLE lk_visit_clean AS SELECT 1 AS hadm_id, 1 AS visit_occurrence_id;
CREATE TEMP TABLE visit_occurrence AS SELECT 1 AS visit_occurrence_id;
CREATE TEMP TABLE person_date_shift_lookup AS SELECT 1 AS person_id, 0 AS offset_days;
CREATE TEMP TABLE measurement AS
SQL
awk '
  /^INSERT INTO @etl_project\.@etl_dataset\.measurement$/ { capture = 1; found++; next }
  capture { print }
  capture && /^;$/ { closed = 1; exit }
  END { if (found != 1 || !closed) exit 1 }
' "$repo_root/etl/etl/cdm_measurement.sql" |
  sed 's/@etl_project\.@etl_dataset\.//g' >> "$query_file"
cat >> "$query_file" <<'SQL'
CREATE TEMP TABLE expected AS
SELECT * FROM UNNEST([
  STRUCT(1 AS id, 42.5 AS number, '___' AS source, CAST(NULL AS INT64) AS operator_id),
  (2, 0.5, '.5', NULL), (3, 8.0, '7', NULL), (4, 1.2, '< 1.2', 4172703),
  (5, -0.25, ' -0.25 ', NULL), (6, CAST(NULL AS FLOAT64), 'HOLD 24 HOURS', NULL),
  (7, NULL, '20/.', NULL), (8, NULL, NULL, NULL), (9, NULL, 'negative', NULL),
  (10, 0.3, '>=.3', 4171755), (11, 2.5, '2.5', NULL), (12, NULL, '1e3', NULL),
  (13, 3.5, NULL, NULL), (14, 0.25, '  < .25  ', 4172703)
]);
ASSERT (SELECT COUNT(*) FROM measurement) = (SELECT COUNT(*) FROM expected)
  AS 'Unexpected measurement row count';
ASSERT NOT EXISTS (
  SELECT 1 FROM expected e
  LEFT JOIN measurement m ON m.trace_id = TO_JSON_STRING(STRUCT(e.id AS labevent_id))
  WHERE m.trace_id IS NULL OR m.value_as_number IS DISTINCT FROM e.number
    OR m.value_source_value IS DISTINCT FROM e.source
    OR m.operator_concept_id IS DISTINCT FROM e.operator_id
) AS 'Unexpected numeric value, source text, or operator in production SQL';
SELECT 'Lab numeric value fixtures passed' AS result;
SQL

bq query --project_id="$project" --use_legacy_sql=false --maximum_bytes_billed=10000000000 < "$query_file"
