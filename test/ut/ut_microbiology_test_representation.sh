#!/usr/bin/env bash
set -euo pipefail

# Run production grouping and microbiology statements against temporary fixtures.
project=${1:?Usage: bash test/ut/ut_microbiology_test_representation.sh BILLING_PROJECT}
repo_root=$(cd "$(dirname "$0")/../.." && pwd)

extract_table() {
  local file=$1 table=$2
  awk -v table="$table" '
    $0 == "CREATE OR REPLACE TABLE @etl_project.@etl_dataset." table " AS" { capture = 1; found = 1 }
    capture { print }
    capture && /^;$/ { exit }
    END { if (!found) exit 1 }
  ' "$repo_root/etl/etl/$file" |
    sed -e 's/CREATE OR REPLACE TABLE @etl_project\.@etl_dataset\./CREATE TEMP TABLE /' \
        -e 's/`@etl_project\.@etl_dataset`\.//g' \
        -e 's/@etl_project\.@etl_dataset\.//g'
}

{
  cat <<'SQL'
CREATE TEMP FUNCTION obf_id_str(value STRING, bits INT64) AS (FARM_FINGERPRINT(value));
CREATE TEMP TABLE src_microbiologyevents AS
SELECT 42 AS subject_id, 10 AS hadm_id, DATETIME '2026-01-01 00:00:00' AS charttime,
       DATE '2026-01-01' AS chartdate, 1 AS spec_itemid, 'screen' AS spec_type_desc,
       100 AS micro_specimen_id, 1 AS test_seq, 11 AS test_itemid,
       CAST(NULL AS INT64) AS org_itemid, CAST(NULL AS STRING) AS org_name,
       'microbiologyevents' AS load_table_id, 'a' AS trace_id
UNION ALL SELECT 42, 10, DATETIME '2026-01-01 00:00:00', DATE '2026-01-01', 1, 'screen', 100, 1, 11, 55, 'organism', 'microbiologyevents', 'b'
UNION ALL SELECT 42, 10, DATETIME '2026-01-01 01:00:00', DATE '2026-01-01', 1, 'screen', 100, 1, 11, 55, 'organism', 'microbiologyevents', 'c'
UNION ALL SELECT 42, 10, DATETIME '2026-01-01 00:00:00', DATE '2026-01-01', 1, 'screen', 100, 2, 11, NULL, NULL, 'microbiologyevents', 'd'
UNION ALL SELECT 42, 10, DATETIME '2026-01-01 00:00:00', DATE '2026-01-01', 1, 'screen', 101, 1, 12, NULL, NULL, 'microbiologyevents', 'e'
UNION ALL SELECT 42, 10, DATETIME '2026-01-01 00:00:00', DATE '2026-01-01', 1, 'screen', NULL, NULL, 11, NULL, NULL, 'microbiologyevents', 'f'
UNION ALL SELECT 42, 10, DATETIME '2026-01-01 00:00:00', DATE '2026-01-01', 1, 'screen', NULL, NULL, 11, NULL, NULL, 'microbiologyevents', 'g'
UNION ALL SELECT 42, 10, DATETIME '2026-01-01 00:00:00', DATE '2026-01-01', 1, 'screen', 100, 1, 11, 56, 'second organism', 'microbiologyevents', 'h'
UNION ALL SELECT 42, 10, DATETIME '2026-01-01 00:00:00', DATE '2026-01-01', 1, 'screen', 102, NULL, 11, NULL, NULL, 'microbiologyevents', 'i'
UNION ALL SELECT 42, 10, DATETIME '2026-01-01 00:00:00', DATE '2026-01-01', 1, 'screen', 102, NULL, 11, NULL, NULL, 'microbiologyevents', 'j'
UNION ALL SELECT 42, 10, DATETIME '2026-01-01 00:00:00', DATE '2026-01-01', 1, 'screen', 103, 1, 13, NULL, NULL, 'microbiologyevents', 'k';
SQL
  extract_table lk_meas_specimen.sql lk_micro_cross_ref
  extract_table lk_meas_specimen.sql lk_meas_organism_clean
  extract_table lk_meas_specimen.sql lk_specimen_clean
  cat <<'SQL'
ASSERT (SELECT COUNT(*) = 6 FROM lk_specimen_clean) AS 'Distinct source specimens and null-key events must remain separate';
ASSERT (SELECT COUNT(DISTINCT trace_id_test) = 8 FROM lk_micro_cross_ref) AS 'Distinct test sequences and null-key events must remain separate';
ASSERT (SELECT COUNT(DISTINCT trace_id_test) = 2 AND COUNT(DISTINCT trace_id_spec) = 1 FROM lk_micro_cross_ref WHERE trace_id_ab IN ('i', 'j')) AS 'Null test sequences must not merge distinct tests';
ASSERT (SELECT COUNT(DISTINCT trace_id_org) = 1 FROM lk_micro_cross_ref WHERE trace_id_ab IN ('b', 'c')) AS 'Antibiotic rows for one organism must group together';
ASSERT (SELECT COUNT(*) = 1 AND LOGICAL_AND(start_datetime = DATETIME '2026-01-01 00:00:00') FROM lk_meas_organism_clean WHERE trace_id = 'b') AS 'Organism grouping must use only its representative row timestamp';
CREATE TEMP TABLE lk_specimen_mapped AS
SELECT FARM_FINGERPRINT(trace_id) AS specimen_id, subject_id, hadm_id, start_datetime,
       'spec-code' AS source_code, 1 AS source_concept_id, unit_id, load_table_id, load_row_id, trace_id
FROM lk_specimen_clean;
CREATE TEMP TABLE lk_meas_organism_mapped AS
SELECT FARM_FINGERPRINT(trace_id) AS measurement_id, subject_id, hadm_id, start_datetime,
       32856 AS type_concept_id, test_itemid, org_itemid,
       IF(test_itemid = 12, 'Observation', 'Measurement') AS target_domain_id,
       IF(test_itemid = 13, NULL, 999) AS target_concept_id, CAST(NULL AS INT64) AS value_as_concept_id,
       org_name AS value_source_value, CAST(test_itemid AS STRING) AS source_code,
       1 AS source_concept_id, trace_id_test, trace_id_spec, unit_id, load_table_id, load_row_id, trace_id
FROM lk_meas_organism_clean;
CREATE TEMP TABLE lk_microbiology_concepts AS
SELECT 1 AS microbiology_specimen_episode_concept_id, 2 AS microbiology_analysis_episode_concept_id,
       3 AS organism_identification_observation_concept_id, 4 AS antimicrobial_susceptibility_observation_concept_id,
       32581 AS episode_type_concept_id;
SQL
  for table in lk_microbiology_episode_specimen lk_microbiology_episode_analysis lk_microbiology_measurement_test lk_microbiology_observation_organism; do
    extract_table lk_microbiology_semantics.sql "$table"
  done
  cat <<'SQL'
ASSERT (SELECT COUNT(*) = 8 AND COUNT(DISTINCT episode_id) = 8 FROM lk_microbiology_episode_analysis) AS 'Each source test has one analysis episode';
ASSERT (SELECT COUNT(*) = 6 AND COUNT(DISTINCT measurement_id) = 6 FROM lk_microbiology_measurement_test) AS 'Only mapped Measurement-domain tests have one measurement per test';
ASSERT (SELECT COUNT(*) = 2 AND LOGICAL_AND(value_as_concept_id IS NULL AND value_source_value IS NOT NULL) FROM lk_microbiology_observation_organism) AS 'Only source organisms are emitted, including unmapped organisms';
ASSERT (SELECT COUNT(*) = 2 AND LOGICAL_AND(m.episode_id = o.episode_id) FROM lk_microbiology_measurement_test m CROSS JOIN lk_microbiology_observation_organism o WHERE m.trace_id = 'a') AS 'Multiple organisms must link to the same test analysis episode';
ASSERT (SELECT COUNT(*) = 1 FROM lk_microbiology_episode_analysis WHERE trace_id = 'k') AS 'Unmapped tests retain an analysis episode';
CREATE TEMP TABLE person AS SELECT 7 AS person_id, '42' AS person_source_value;
CREATE TEMP TABLE lk_visit_clean AS SELECT 10 AS hadm_id, 8 AS visit_occurrence_id;
CREATE TEMP TABLE visit_occurrence AS SELECT 8 AS visit_occurrence_id;
CREATE TEMP TABLE person_date_shift_lookup AS SELECT 7 AS person_id, 2 AS offset_days;
CREATE TEMP TABLE actual_measurement AS
SQL
  awk '
    /^-- Microbiology - one measurement per mapped source test/ { marker = 1 }
    marker && /^INSERT INTO @etl_project\.@etl_dataset\.measurement/ { capture = 1; found = 1; next }
    capture { print }
    capture && /^;$/ { exit }
    END { if (!found) exit 1 }
  ' "$repo_root/etl/etl/cdm_measurement.sql" | sed 's/@etl_project\.@etl_dataset\.//g'
  cat <<'SQL'
ASSERT (SELECT COUNT(*) = 6 AND LOGICAL_AND(measurement_date = DATE '2026-01-03' AND value_as_number IS NULL AND value_as_concept_id IS NULL AND meas_event_field_concept_id = 798885) FROM actual_measurement) AS 'Test measurements must be date shifted without inventing results';
CREATE TEMP TABLE lk_meas_ab_mapped AS
SELECT FARM_FINGERPRINT(CONCAT('ast|', trace_id)) AS measurement_id, subject_id, hadm_id, start_datetime,
       1 AS target_concept_id, 32856 AS type_concept_id, 1 AS value_as_concept_id,
       'S' AS value_source_value, 'drug' AS source_code, 1 AS source_concept_id,
       1 AS operator_concept_id, 1.0 AS value_as_number, 'micro.antibiotics' AS unit_id,
       load_table_id, load_row_id, CONCAT('ast|', trace_id) AS trace_id, trace_id AS trace_id_org
FROM lk_meas_organism_mapped WHERE org_itemid IS NOT NULL
UNION ALL
SELECT FARM_FINGERPRINT('ast|missing'), 42, 10, DATETIME '2026-01-01 00:00:00',
       1, 32856, 1, 'S', 'drug', 1, 1, 1.0, 'micro.antibiotics',
       'microbiologyevents', 0, 'ast|missing', 'a';
SQL
  for table in lk_microbiology_observation_ast lk_microbiology_measurement_ast; do
    extract_table lk_microbiology_semantics.sql "$table"
  done
  cat <<'SQL'
CREATE TEMP TABLE observation AS
SQL
  awk '
    /^-- microbiology organism observations/ { marker = 1 }
    marker && /^INSERT INTO @etl_project\.@etl_dataset\.observation/ { capture = 1; found = 1; next }
    capture { print }
    capture && /^;$/ { exit }
    END { if (!found) exit 1 }
  ' "$repo_root/etl/etl/cdm_observation.sql" | sed 's/@etl_project\.@etl_dataset\.//g'
  awk '
    /^-- microbiology AST interpretation observations/ { marker = 1 }
    marker && /^INSERT INTO @etl_project\.@etl_dataset\.observation/ { capture = 1; found = 1 }
    capture { print }
    capture && /^;$/ { exit }
    END { if (!found) exit 1 }
  ' "$repo_root/etl/etl/cdm_observation.sql" | sed 's/@etl_project\.@etl_dataset\.//g'
  cat <<'SQL'
CREATE TEMP TABLE measurement AS SELECT * FROM actual_measurement WHERE FALSE;
SQL
  awk '
    /^-- Microbiology - AST MIC/ { marker = 1 }
    marker && /^INSERT INTO @etl_project\.@etl_dataset\.measurement/ { capture = 1; found = 1 }
    capture { print }
    capture && /^;$/ { exit }
    END { if (!found) exit 1 }
  ' "$repo_root/etl/etl/cdm_measurement.sql" | sed 's/@etl_project\.@etl_dataset\.//g'
  cat <<'SQL'
ASSERT (SELECT COUNT(*) = 2 AND LOGICAL_AND(o.observation_event_id = a.organism_measurement_id AND o.obs_event_field_concept_id = 1147165)
        FROM observation o JOIN lk_microbiology_observation_ast a ON o.observation_id = a.observation_id WHERE a.trace_id != 'ast|missing') AS 'AST observations must reference their own organism';
ASSERT (SELECT COUNT(*) = 2 AND LOGICAL_AND(m.measurement_event_id = a.organism_measurement_id AND m.meas_event_field_concept_id = 1147165)
        FROM measurement m JOIN lk_microbiology_measurement_ast a ON m.measurement_id = a.measurement_id WHERE a.trace_id != 'ast|missing') AS 'AST measurements must reference their own organism';
ASSERT (SELECT COUNT(*) = 1 AND LOGICAL_AND(observation_event_id IS NULL AND obs_event_field_concept_id IS NULL) FROM observation WHERE trace_id = 'ast|missing') AS 'AST observations without an organism must not dangle';
ASSERT (SELECT COUNT(*) = 1 AND LOGICAL_AND(measurement_event_id IS NULL AND meas_event_field_concept_id IS NULL) FROM measurement WHERE trace_id = 'ast|missing') AS 'AST measurements without an organism must not dangle';
SQL
} | bq --project_id="$project" query --use_legacy_sql=false
