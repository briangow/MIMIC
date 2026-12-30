#!/usr/bin/env bash
set -euo pipefail

# Run the production statements against session-scoped fixtures only.
project=${1:?Usage: bash test/ut/ut_microbiology_event_links.sh BILLING_PROJECT}
repo_root=$(cd "$(dirname "$0")/../.." && pwd)

extract_table() {
  local table=$1
  awk -v table="$table" '
    $0 == "CREATE OR REPLACE TABLE @etl_project.@etl_dataset." table " AS" { capture = 1; found = 1 }
    capture { print }
    capture && /^;$/ { exit }
    END { if (!found) exit 1 }
  ' "$repo_root/etl/etl/lk_microbiology_semantics.sql" |
    sed -e 's/CREATE OR REPLACE TABLE @etl_project\.@etl_dataset\./CREATE TEMP TABLE /' \
        -e 's/`@etl_project\.@etl_dataset`\.//g' \
        -e 's/@etl_project\.@etl_dataset\.//g'
}

{
  cat <<'SQL'
CREATE TEMP TABLE lk_microbiology_concepts AS
SELECT 1 AS organism_identification_observation_concept_id,
       2 AS antimicrobial_susceptibility_observation_concept_id;
CREATE TEMP TABLE lk_microbiology_episode_specimen AS
SELECT 100 AS episode_id, 201 AS specimen_id, 42 AS subject_id, 'spec' AS trace_id;
CREATE TEMP TABLE lk_microbiology_episode_analysis AS
SELECT 100 AS episode_id, 100 AS episode_parent_id, 202 AS organism_measurement_id,
       'org' AS trace_id;
CREATE TEMP TABLE lk_meas_organism_mapped AS
SELECT 202 AS measurement_id, 42 AS subject_id, 1 AS hadm_id,
       DATETIME '2026-01-01 00:00:00' AS start_datetime, 1 AS type_concept_id,
       1 AS value_as_concept_id, 'value' AS value_source_value, 'code' AS source_code,
       1 AS source_concept_id, 'unit' AS unit_id, 'source' AS load_table_id,
       1 AS load_row_id, 'org' AS trace_id, 'org' AS trace_id_test, 1 AS org_itemid;
CREATE TEMP TABLE lk_meas_ab_mapped AS
SELECT 203 AS measurement_id, 42 AS subject_id, 1 AS hadm_id,
       DATETIME '2026-01-01 00:00:00' AS start_datetime, 1 AS target_concept_id,
       1 AS type_concept_id, 1 AS value_as_concept_id, 'value' AS value_source_value,
       'code' AS source_code, 1 AS source_concept_id, 1 AS operator_concept_id,
       1.0 AS value_as_number, 'unit' AS unit_id, 'source' AS load_table_id,
       1 AS load_row_id, 'ast' AS trace_id, 'org' AS trace_id_org;
SQL

  for table in lk_microbiology_observation_organism lk_microbiology_observation_ast lk_microbiology_measurement_ast; do
    extract_table "$table"
  done

  cat <<'SQL'
ASSERT (SELECT COUNT(*) = 1 AND LOGICAL_AND(episode_id = 100 AND obs_event_field_concept_id = 798885)
        FROM lk_microbiology_observation_organism) AS 'Organism observation must reference episode.episode_id';
ASSERT (SELECT COUNT(*) = 1 AND LOGICAL_AND(episode_id = 100 AND organism_measurement_id = 202 AND obs_event_field_concept_id = 1147165)
        FROM lk_microbiology_observation_ast) AS 'AST observation must identify its organism';
ASSERT (SELECT COUNT(*) = 1 AND LOGICAL_AND(episode_id = 100 AND organism_measurement_id = 202 AND meas_event_field_concept_id = 1147165)
        FROM lk_microbiology_measurement_ast) AS 'AST measurement must identify its organism';

-- Each scenario has four source links, one for each event type.
CREATE TEMP TABLE scenarios AS
SELECT 101 AS episode_id, 1000 AS id_offset UNION ALL -- missing target
SELECT 102, 2000 UNION ALL                            -- missing episode
SELECT 103, 3000 UNION ALL                            -- cross-person target
SELECT 104, 4000 UNION ALL                            -- duplicate target and episode IDs
SELECT 105, 5000;                                     -- episode belongs to another person
SQL

  for spec in \
    'lk_microbiology_episode_specimen specimen_id' \
    'lk_microbiology_observation_organism observation_id' \
    'lk_microbiology_observation_ast observation_id' \
    'lk_microbiology_measurement_ast measurement_id'; do
    read -r table id <<< "$spec"
    printf 'INSERT INTO %s SELECT src.* REPLACE (s.episode_id AS episode_id, src.%s + s.id_offset AS %s) FROM %s src CROSS JOIN scenarios s WHERE src.episode_id = 100;\n' "$table" "$id" "$id" "$table"
  done

  cat <<'SQL'
CREATE TEMP TABLE lk_microbiology_measurement_test AS
SELECT 100 AS episode_id, 204 AS measurement_id
UNION ALL SELECT episode_id, 204 + id_offset FROM scenarios;
CREATE TEMP TABLE person AS SELECT 10 AS person_id, '42' AS person_source_value;
CREATE TEMP TABLE episode AS
SELECT 100 AS episode_id, 10 AS person_id UNION ALL
SELECT 101, 10 UNION ALL SELECT 103, 10 UNION ALL SELECT 104, 10 UNION ALL
SELECT 104, 10 UNION ALL SELECT 105, 20;
CREATE TEMP TABLE specimen AS
SELECT 201 AS specimen_id, 10 AS person_id UNION ALL SELECT 2201, 10 UNION ALL
SELECT 3201, 20 UNION ALL SELECT 4201, 10 UNION ALL SELECT 4201, 10 UNION ALL
SELECT 5201, 10;
CREATE TEMP TABLE observation AS
SELECT 202 AS observation_id, 10 AS person_id UNION ALL SELECT 203, 10 UNION ALL
SELECT 2202, 10 UNION ALL SELECT 2203, 10 UNION ALL
SELECT 3202, 20 UNION ALL SELECT 3203, 20 UNION ALL
SELECT 4202, 10 UNION ALL SELECT 4202, 10 UNION ALL
SELECT 4203, 10 UNION ALL SELECT 4203, 10 UNION ALL
SELECT 5202, 10 UNION ALL SELECT 5203, 10;
CREATE TEMP TABLE measurement AS
SELECT 203 AS measurement_id, 10 AS person_id UNION ALL SELECT 2203, 10 UNION ALL
SELECT 3203, 20 UNION ALL SELECT 4203, 10 UNION ALL SELECT 4203, 10 UNION ALL
SELECT 5203, 10 UNION ALL
SELECT 204, 10 UNION ALL SELECT 2204, 10 UNION ALL SELECT 3204, 20 UNION ALL
SELECT 4204, 10 UNION ALL SELECT 4204, 10 UNION ALL SELECT 5204, 10;
CREATE TEMP TABLE episode_event (
  episode_id INT64, event_id INT64, episode_event_field_concept_id INT64, unit_id STRING
);
SQL

  awk '
    /^INSERT INTO @etl_project\.@etl_dataset\.episode_event/ { capture = 1; count++ }
    capture { print }
    capture && /^;$/ { capture = 0 }
    END { if (count != 5 || capture) exit 1 }
  ' "$repo_root/etl/etl/cdm_episode_event.sql" |
    sed -e 's/`@etl_project\.@etl_dataset`\.//g' \
        -e 's/@etl_project\.@etl_dataset\.//g'

  cat <<'SQL'
CREATE TEMP TABLE expected AS
SELECT 100 AS episode_id, 201 AS event_id, 1147049 AS episode_event_field_concept_id, 'episode_event.micro.specimen' AS unit_id UNION ALL
SELECT 100, 202, 1147165, 'episode_event.micro.organism_observation' UNION ALL
SELECT 100, 203, 1147165, 'episode_event.micro.ast_observation' UNION ALL
SELECT 100, 203, 1147138, 'episode_event.micro.ast_measurement' UNION ALL
SELECT 100, 204, 1147138, 'episode_event.micro.test_measurement' UNION ALL
SELECT 104, 4201, 1147049, 'episode_event.micro.specimen' UNION ALL
SELECT 104, 4202, 1147165, 'episode_event.micro.organism_observation' UNION ALL
SELECT 104, 4203, 1147165, 'episode_event.micro.ast_observation' UNION ALL
SELECT 104, 4203, 1147138, 'episode_event.micro.ast_measurement' UNION ALL
SELECT 104, 4204, 1147138, 'episode_event.micro.test_measurement';
ASSERT (SELECT COUNT(*) = 10 FROM episode_event) AS 'Only valid links must be retained, without multiplication';
ASSERT NOT EXISTS (SELECT * FROM expected EXCEPT DISTINCT SELECT * FROM episode_event)
  AS 'All expected valid links and field concepts must be present';
ASSERT NOT EXISTS (SELECT * FROM episode_event EXCEPT DISTINCT SELECT * FROM expected)
  AS 'Missing and cross-person targets or episodes must not produce links';
SQL
} | bq --project_id="$project" query --use_legacy_sql=false
