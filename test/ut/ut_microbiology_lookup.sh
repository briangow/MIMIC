#!/usr/bin/env bash
set -euo pipefail

# Execute the production matching query against temporary BigQuery fixtures.
project=${1:?Usage: bash test/ut/ut_microbiology_lookup.sh BILLING_PROJECT}
repo_root=$(cd "$(dirname "$0")/../.." && pwd)
query_file=$(mktemp)
trap 'rm -f "$query_file"' EXIT

cat > "$query_file" <<'SQL'
CREATE TEMP TABLE lk_d_micro_clean (
  itemid INT64, source_code STRING, alt_source_code STRING, source_label STRING,
  source_vocabulary_id STRING, source_concept_class_id STRING
);
INSERT INTO lk_d_micro_clean VALUES
  (1, '1', NULL, 'Name match', 'MIMIC4', 'm4_micro_spec'),
  (2, '2', NULL, 'Name match', 'MIMIC4', 'm4_micro_spec'),
  (3, '3', NULL, 'Synonym match', 'MIMIC4', 'm4_micro_org'),
  (4, '4', NULL, 'Unmapped', 'MIMIC4', 'm4_micro_ab'),
  (5, '5', NULL, 'No target', 'MIMIC4', 'm4_micro_test'),
  (6, '6', NULL, 'Unmapped specimen', 'MIMIC4', 'm4_micro_spec'),
  (NULL, 'S', NULL, 'S', 'MIMIC4', 'm4_micro_interp'),
  (NULL, 'I', NULL, 'I', 'MIMIC4', 'm4_micro_interp');

CREATE TEMP TABLE voc_concept (
  concept_id INT64, concept_code STRING, concept_name STRING, vocabulary_id STRING,
  concept_class_id STRING, domain_id STRING, standard_concept STRING, invalid_reason STRING
);
INSERT INTO voc_concept VALUES
  (101, '1', 'Code match', 'MIMIC4', 'm4_micro_spec', 'Specimen', NULL, NULL),
  (102, 'different', 'Name match', 'MIMIC4', 'm4_micro_spec', 'Specimen', NULL, NULL),
  (103, 'different', 'Synonym concept', 'MIMIC4', 'm4_micro_org', 'Observation', NULL, NULL),
  (104, 'S', 'Susceptible', 'MIMIC4', 'm4_micro_interp', 'Meas Value', NULL, NULL),
  (105, '5', 'No target', 'MIMIC4', 'm4_micro_test', 'Measurement', NULL, NULL),
  (201, 'target1', 'Target 1', 'SNOMED', 'x', 'Specimen', 'S', NULL),
  (202, 'target2', 'Target 2', 'SNOMED', 'x', 'Specimen', 'S', NULL),
  (203, 'target3', 'Target 3', 'SNOMED', 'x', 'Observation', 'S', NULL),
  (204, 'target4', 'Target 4', 'SNOMED', 'x', 'Meas Value', 'S', NULL);
CREATE TEMP TABLE voc_concept_synonym (concept_id INT64, concept_synonym_name STRING);
INSERT INTO voc_concept_synonym VALUES (103, 'Synonym match');
CREATE TEMP TABLE voc_concept_relationship (concept_id_1 INT64, concept_id_2 INT64, relationship_id STRING);
INSERT INTO voc_concept_relationship VALUES
  (101, 201, 'Maps to'), (102, 202, 'Maps to'),
  (103, 203, 'Maps to'), (104, 204, 'Maps to');

CREATE TEMP TABLE actual AS
SQL

awk '/^WITH code_match AS \(/ { capture = 1 } capture { print } capture && /^;$/ { exit }' \
  "$repo_root/etl/etl/lk_meas_specimen.sql" | \
  sed 's/@etl_project\.@etl_dataset\.//g' >> "$query_file"

cat >> "$query_file" <<'SQL'
ASSERT (SELECT COUNT(*) = 8 FROM actual) AS 'Every source must have exactly one result';
ASSERT (SELECT source_concept_id = 101 AND target_concept_id = 201 FROM actual WHERE itemid = 1) AS 'Code matching must take priority';
ASSERT (SELECT source_concept_id = 102 AND target_concept_id = 202 FROM actual WHERE itemid = 2) AS 'Name fallback must resolve';
ASSERT (SELECT source_concept_id = 103 AND target_concept_id = 203 FROM actual WHERE itemid = 3) AS 'Synonym fallback must resolve';
ASSERT (SELECT source_concept_id IS NULL AND target_concept_id IS NULL FROM actual WHERE itemid = 4) AS 'Unmapped item must be retained';
ASSERT (SELECT source_concept_id = 105 AND target_concept_id IS NULL FROM actual WHERE itemid = 5) AS 'Source concept without target must be retained';
ASSERT (SELECT source_concept_id = 104 AND target_concept_id = 204 FROM actual WHERE itemid IS NULL AND source_code = 'S') AS 'Null-item interpretation code must resolve';
ASSERT (SELECT source_concept_id IS NULL AND target_concept_id IS NULL FROM actual WHERE itemid IS NULL AND source_code = 'I') AS 'Unmapped null-item interpretation must be retained';
SQL

cat >> "$query_file" <<'SQL'
CREATE TEMP FUNCTION obf_id_str(value STRING, bits INT64) AS (CAST(1 AS INT64));
CREATE TEMP TABLE src_microbiologyevents AS
SELECT 42 AS subject_id, 10 AS hadm_id, 1 AS spec_itemid, 'Sample description' AS spec_type_desc,
       100 AS micro_specimen_id, 5 AS test_itemid, CAST(NULL AS INT64) AS org_itemid,
       CAST(NULL AS STRING) AS org_name, 'microbiologyevents' AS load_table_id, 'event-trace' AS trace_id
UNION ALL
SELECT 42, 10, 6, 'Unmapped description', 101, 5, NULL, NULL, 'microbiologyevents', 'unmapped-trace';
CREATE TEMP TABLE lk_micro_cross_ref AS
SELECT DATETIME '2026-01-01 00:00:00' AS start_datetime,
       trace_id AS trace_id_org, trace_id AS trace_id_test, trace_id AS trace_id_spec
FROM src_microbiologyevents;
CREATE TEMP TABLE lk_micro_hadm_id (event_trace_id STRING, hadm_id INT64, row_num INT64);
CREATE TEMP TABLE lk_d_micro_concept AS SELECT * FROM actual;
SQL

for table in lk_meas_organism_clean lk_specimen_clean lk_specimen_mapped; do
  awk -v table="$table" '
    $0 == "CREATE OR REPLACE TABLE @etl_project.@etl_dataset." table " AS" { capture = 1 }
    capture { print }
    capture && /^;$/ { exit }
  ' "$repo_root/etl/etl/lk_meas_specimen.sql" | \
    sed -e 's/CREATE OR REPLACE TABLE @etl_project\.@etl_dataset\./CREATE TEMP TABLE /' \
        -e 's/`@etl_project\.@etl_dataset`\.//g' \
        -e 's/@etl_project\.@etl_dataset\.//g' >> "$query_file"
done

cat >> "$query_file" <<'SQL'
INSERT INTO lk_specimen_mapped
SELECT * REPLACE ('Measurement' AS target_domain_id, 999 AS target_concept_id, 'test-label-trace' AS trace_id)
FROM lk_specimen_mapped WHERE trace_id = 'event-trace';
INSERT INTO lk_specimen_mapped
SELECT * REPLACE ('Measurement' AS target_domain_id, 999 AS target_concept_id,
                  CAST(NULL AS INT64) AS micro_specimen_id, 'no-id-trace' AS trace_id)
FROM lk_specimen_mapped WHERE trace_id = 'event-trace';
CREATE TEMP TABLE person AS SELECT 100 AS person_id, '42' AS person_source_value;
CREATE TEMP TABLE person_date_shift_lookup AS SELECT 100 AS person_id, 0 AS offset_days;
CREATE TEMP TABLE actual_specimen AS
SQL
awk '/^INSERT INTO @etl_project\.@etl_dataset\.specimen/ { capture = 1; next } capture { print } capture && /^;$/ { exit }' \
  "$repo_root/etl/etl/cdm_specimen.sql" | \
  sed 's/@etl_project\.@etl_dataset\.//g' >> "$query_file"
cat >> "$query_file" <<'SQL'
ASSERT (SELECT COUNT(*) = 3 FROM actual_specimen) AS 'Mapped and source-identified specimens must be emitted';
ASSERT (SELECT specimen_concept_id = 0 FROM actual_specimen WHERE specimen_source_id = 'test-label-trace') AS 'Non-Specimen concepts must not be used as specimen concepts';
ASSERT NOT EXISTS (SELECT 1 FROM actual_specimen WHERE specimen_source_id = 'no-id-trace') AS 'Non-Specimen mapping without source specimen ID must not create a specimen';
ASSERT (SELECT specimen_source_value = 'Sample description' AND specimen_concept_id = 201 FROM actual_specimen WHERE specimen_source_id = 'event-trace') AS 'Description and source ID must survive into specimen';
ASSERT (SELECT specimen_source_value = 'Unmapped description' AND specimen_concept_id = 0 FROM actual_specimen WHERE specimen_source_id = 'unmapped-trace') AS 'Unmapped specimen must retain description and use concept 0';
SQL

bq --project_id="$project" query --use_legacy_sql=false < "$query_file"
