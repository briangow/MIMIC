#!/usr/bin/env bash
set -euo pipefail

project=${1:?Usage: bash test/ut/ut_observation_source_values.sh BILLING_PROJECT}
repo_root=$(cd "$(dirname "$0")/../.." && pwd)

{
  cat <<'SQL'
CREATE TEMP FUNCTION obf_id_str(value STRING, bits INT64) AS (FARM_FINGERPRINT(value));
CREATE TEMP TABLE `_SESSION.person` AS SELECT 1 AS person_id, '1' AS person_source_value;
CREATE TEMP TABLE `_SESSION.lk_visit_clean` AS SELECT 10 AS hadm_id, 100 AS visit_occurrence_id;
CREATE TEMP TABLE `_SESSION.visit_occurrence` AS SELECT 100 AS visit_occurrence_id;
CREATE TEMP TABLE `_SESSION.person_date_shift_lookup` AS SELECT 1 AS person_id, 0 AS offset_days;
CREATE TEMP TABLE `_SESSION.visit_detail` AS
SELECT 1 AS person_id, 100 AS visit_occurrence_id, 1000 AS visit_detail_id,
       DATETIME '2026-01-01 00:00:00' AS visit_detail_start_datetime,
       DATETIME '2026-01-02 00:00:00' AS visit_detail_end_datetime;
CREATE TEMP TABLE `_SESSION.lk_observation_mapped` AS
SELECT 1 AS subject_id, 10 AS hadm_id, DATETIME '2026-01-01 01:00:00' AS start_datetime,
       10 AS target_concept_id, 1 AS type_concept_id, 'English' AS value_as_string,
       2 AS value_as_concept_id, 'Language' AS source_code, 3 AS source_concept_id,
       'admissions.language' AS unit_id, 'admissions' AS load_table_id,
       1 AS load_row_id, 'admission' AS trace_id, 'Observation' AS target_domain_id
UNION ALL
SELECT 1, 10, DATETIME '2026-01-01 01:00:00', 11, 1, 'DRG description',
       CAST(NULL AS INT64), '123', 3, 'drgcodes.description', 'drgcodes', 2, 'drg', 'Observation';
CREATE TEMP TABLE `_SESSION.lk_inputevents_mapped` AS
SELECT 201 AS inputevent_id, 1 AS subject_id, 10 AS hadm_id,
       DATETIME '2026-01-01 01:00:00' AS start_datetime, 12 AS target_concept_id,
       1 AS type_concept_id, 12.5 AS quantity, 99.0 AS rate, 1 AS unit_concept_id,
       '456' AS source_code, 3 AS source_concept_id, 'mL' AS quantity_source_value,
       'drug.inputevents' AS unit_id, 'inputevents' AS load_table_id,
       3 AS load_row_id, 'input-1' AS trace_id, 'Observation' AS target_domain_id
UNION ALL
SELECT 202, 1, 10, DATETIME '2026-01-01 01:00:00', 12, 1,
       CAST(NULL AS FLOAT64), 99.0, 1, '456', 3, 'mL', 'drug.inputevents',
       'inputevents', 4, 'input-2', 'Observation';
SQL

  awk '
    /^CREATE OR REPLACE TABLE @etl_project\.@etl_dataset\.observation$/ { capture = 1 }
    /^INSERT INTO @etl_project\.@etl_dataset\.observation$/ { insert++; capture = (insert == 1 || insert == 6) }
    capture { print }
    capture && /^;$/ { capture = 0; count++ }
    END { if (count != 3 || insert != 9 || capture) exit 1 }
  ' "$repo_root/etl/etl/cdm_observation.sql" |
    sed -e 's/CREATE OR REPLACE TABLE @etl_project\.@etl_dataset\./CREATE TEMP TABLE `_SESSION`./' \
        -e 's/`@etl_project\.@etl_dataset`\.obf_id_str/obf_id_str/g' \
        -e 's/@etl_project\.@etl_dataset\./`_SESSION`./g'

  cat <<'SQL'
ASSERT (SELECT COUNT(*) = 2 AND LOGICAL_AND(value_source_value = value_as_string)
        FROM `_SESSION.observation` WHERE unit_id IN ('observation.admissions.language', 'observation.drgcodes.description'))
  AS 'Admission and DRG source text must be preserved';
ASSERT (SELECT value_as_number = 12.5 AND value_source_value = '12.5'
        FROM `_SESSION.observation` WHERE observation_id = 201)
  AS 'Input-event source value must use amount rather than rate';
ASSERT (SELECT value_as_number IS NULL AND value_source_value IS NULL
        FROM `_SESSION.observation` WHERE observation_id = 202)
  AS 'A missing amount must not be replaced by the rate';
SQL
} | bq query --project_id="$project" --use_legacy_sql=false
