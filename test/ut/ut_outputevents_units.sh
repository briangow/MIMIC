#!/usr/bin/env bash
set -euo pipefail

project=${1:?Usage: bash test/ut/ut_outputevents_units.sh BILLING_PROJECT}
repo_root=$(cd "$(dirname "$0")/../.." && pwd)
query_file=$(mktemp)
trap 'rm -f "$query_file"' EXIT

cat > "$query_file" <<'SQL'
CREATE TEMP TABLE person AS SELECT 1 AS person_id, '1' AS person_source_value;
CREATE TEMP TABLE lk_visit_clean AS SELECT 10 AS hadm_id, 100 AS visit_occurrence_id;
CREATE TEMP TABLE visit_occurrence AS SELECT 100 AS visit_occurrence_id;
CREATE TEMP TABLE person_date_shift_lookup AS SELECT 1 AS person_id, 0 AS offset_days;
CREATE TEMP TABLE lk_outputevents_mapped AS
SELECT id AS measurement_id, 1 AS subject_id, 10 AS hadm_id,
       DATETIME '2026-01-01 01:00:00' AS start_datetime,
       target_domain_id, 3014315 AS target_concept_id, 32817 AS type_concept_id,
       5.0 AS value_as_number, 0 AS value_as_concept_id, unit_concept_id,
       '226559' AS source_code, 42 AS source_concept_id, unit_source_value,
       '5' AS value_source_value, 'meas.outputevents' AS unit_id,
       'outputevents' AS load_table_id, id AS load_row_id, CAST(id AS STRING) AS trace_id
FROM UNNEST([
  STRUCT(1 AS id, 'Measurement' AS target_domain_id, 8587 AS unit_concept_id, 'mL' AS unit_source_value),
  (2, 'Measurement', 0, 'unknown'),
  (3, 'Measurement', CAST(NULL AS INT64), CAST(NULL AS STRING)),
  (4, 'Observation', 8587, 'mL'),
  (5, 'Observation', 0, 'unknown'),
  (6, 'Observation', NULL, NULL),
  (7, CAST(NULL AS STRING), 8587, 'mL')
]);
SQL

for domain in measurement observation; do
  awk -v domain="$domain" '
    $0 == "CREATE OR REPLACE TABLE @etl_project.@etl_dataset." domain { schema = 1; schemas++ }
    schema { print }
    schema && /^;$/ { schema = 0; schema_closed++ }
    /^-- Outputevents/ { output_rule = 1 }
    output_rule && /^INSERT INTO / { capture = 1; inserts++ }
    capture { print }
    capture && /^;$/ { capture = 0; closed++; exit }
    END { if (schemas != 1 || schema_closed != 1 || inserts != 1 || closed != 1) exit 1 }
  ' "$repo_root/etl/etl/cdm_${domain}.sql" |
    sed -e 's/CREATE OR REPLACE TABLE @etl_project\.@etl_dataset\./CREATE TEMP TABLE /' \
        -e 's/`@etl_project`\.@etl_dataset\.//g' \
        -e 's/@etl_project\.@etl_dataset\.//g' >> "$query_file"
done

cat >> "$query_file" <<'SQL'
CREATE TEMP TABLE actual AS
SELECT measurement_id AS id, unit_concept_id, unit_source_value, value_as_number,
       measurement_concept_id AS concept_id FROM measurement
UNION ALL
SELECT observation_id, unit_concept_id, unit_source_value, value_as_number,
       observation_concept_id FROM observation;
ASSERT (SELECT COUNT(*) FROM measurement) = 4 AS 'Unexpected Measurement row count';
ASSERT (SELECT COUNT(*) FROM observation) = 3 AS 'Unexpected Observation row count';
ASSERT NOT EXISTS (
  SELECT 1 FROM lk_outputevents_mapped e LEFT JOIN actual a ON a.id = e.measurement_id
  WHERE a.id IS NULL OR a.unit_concept_id IS DISTINCT FROM e.unit_concept_id
    OR a.unit_source_value IS DISTINCT FROM e.unit_source_value
    OR a.value_as_number IS DISTINCT FROM e.value_as_number
    OR a.concept_id IS DISTINCT FROM e.target_concept_id
) AS 'Output event units or other fields did not propagate';
SELECT 'Output-event unit fixtures passed' AS result;
SQL

bq query --project_id="$project" --use_legacy_sql=false --maximum_bytes_billed=10000000000 < "$query_file"
