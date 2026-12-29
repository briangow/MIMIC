#!/usr/bin/env bash
set -euo pipefail
project=${1:?Usage: bash test/ut/ut_procedure_occurrence_ids.sh BILLING_PROJECT}
repo_root=$(cd "$(dirname "$0")/../.." && pwd)
{
  echo 'CREATE TEMP FUNCTION obf_id_str(value STRING, bits INT64) AS (FARM_FINGERPRINT(value));'
  cat "$repo_root/test/ut/fixture_procedure_occurrence_ids.sql"
  awk '/^CREATE OR REPLACE TABLE @etl_project\.@etl_dataset\.procedure_occurrence$/ {exit} /^CREATE TEMP TABLE `_SESSION.procedure_occurrence_keyed` AS/ {capture=1} capture {print}' "$repo_root/etl/etl/cdm_procedure_occurrence.sql" |
    sed \
        -e 's/`@etl_project\.@etl_dataset`\.obf_id_str/obf_id_str/g' \
        -e 's/@etl_project\.@etl_dataset\./`_SESSION`./g'
  cat <<'SQL'
ASSERT (SELECT COUNT(*) = 12 AND COUNT(DISTINCT procedure_occurrence_id) = 12 FROM `_SESSION.procedure_occurrence_identified`)
  AS 'Different source rows and identical copies must all receive unique IDs';
ASSERT (SELECT COUNT(DISTINCT procedure_occurrence_id) = 3 FROM `_SESSION.procedure_occurrence_identified` WHERE load_row_id IN (1,3,4))
  AS 'Identical source rows must be retained and numbered';
ASSERT (SELECT COUNT(DISTINCT identity_key) = 1 FROM `_SESSION.procedure_occurrence_keyed` WHERE load_row_id IN (1,3,4))
  AS 'Exact copies must share a source key';
ASSERT (SELECT COUNT(DISTINCT identity_key) = 2 FROM `_SESSION.procedure_occurrence_keyed` WHERE load_row_id IN (1,2))
  AS 'Different chart items and values must have different keys';
ASSERT (SELECT COUNT(DISTINCT identity_key) = 2 FROM `_SESSION.procedure_occurrence_keyed` WHERE load_row_id IN (5,6))
  AS 'Different procedure order IDs must have different keys';
ASSERT (SELECT COUNT(DISTINCT identity_key) = 2 FROM `_SESSION.procedure_occurrence_keyed` WHERE load_row_id IN (9,10))
  AS 'Different ICD sequence numbers must have different keys';
ASSERT (SELECT COUNT(DISTINCT identity_key) = 2 FROM `_SESSION.procedure_occurrence_keyed` WHERE load_row_id IN (11,12))
  AS 'Different source namespaces must have different keys';
CREATE TEMP TABLE `_SESSION.first_build` AS SELECT * FROM `_SESSION.procedure_occurrence_identified`;
UPDATE `_SESSION.procedure_occurrence_staged` SET load_row_id = load_row_id + 100 WHERE TRUE;
UPDATE `_SESSION.src_chartevents` SET load_row_id = load_row_id + 100 WHERE TRUE;
UPDATE `_SESSION.src_datetimeevents` SET load_row_id = load_row_id + 100 WHERE TRUE;
UPDATE `_SESSION.src_procedureevents` SET load_row_id = load_row_id + 100 WHERE TRUE;
UPDATE `_SESSION.src_procedures_icd` SET load_row_id = load_row_id + 100 WHERE TRUE;
UPDATE `_SESSION.src_inputevents` SET load_row_id = load_row_id + 100 WHERE TRUE;
SQL
  awk '/^CREATE OR REPLACE TABLE @etl_project\.@etl_dataset\.procedure_occurrence$/ {exit} /^CREATE TEMP TABLE `_SESSION.procedure_occurrence_keyed` AS/ {capture=1} capture {print}' "$repo_root/etl/etl/cdm_procedure_occurrence.sql" |
    sed \
        -e 's/CREATE TEMP TABLE `_SESSION.procedure_occurrence_keyed`/CREATE OR REPLACE TEMP TABLE `_SESSION.procedure_occurrence_keyed`/' \
        -e 's/CREATE TEMP TABLE `_SESSION.procedure_occurrence_identified`/CREATE OR REPLACE TEMP TABLE `_SESSION.procedure_occurrence_identified`/' \
        -e 's/`@etl_project\.@etl_dataset`\.obf_id_str/obf_id_str/g' \
        -e 's/@etl_project\.@etl_dataset\./`_SESSION`./g'
  cat <<'SQL'
ASSERT NOT EXISTS (
  SELECT procedure_occurrence_id FROM `_SESSION.first_build`
  EXCEPT DISTINCT SELECT procedure_occurrence_id FROM `_SESSION.procedure_occurrence_identified`
) AND NOT EXISTS (
  SELECT procedure_occurrence_id FROM `_SESSION.procedure_occurrence_identified`
  EXCEPT DISTINCT SELECT procedure_occurrence_id FROM `_SESSION.first_build`
) AS 'Restaging must preserve the ID set for unchanged source rows';
ASSERT NOT EXISTS (
  SELECT load_row_id + 100 AS load_row_id, procedure_occurrence_id FROM `_SESSION.first_build` WHERE load_row_id NOT IN (1,3,4)
  EXCEPT DISTINCT
  SELECT load_row_id, procedure_occurrence_id FROM `_SESSION.procedure_occurrence_identified` WHERE load_row_id NOT IN (101,103,104)
) AS 'Distinguishable source rows must retain their IDs after restaging';
SQL
} | bq query --project_id="$project" --use_legacy_sql=false

expect_failure() {
  local scenario=$1 expected=$2 result
  if result=$(
    {
      if [[ $scenario == collision ]]; then
        echo 'CREATE TEMP FUNCTION obf_id_str(value STRING, bits INT64) AS (0);'
      else
        echo 'CREATE TEMP FUNCTION obf_id_str(value STRING, bits INT64) AS (FARM_FINGERPRINT(value));'
      fi
      cat "$repo_root/test/ut/fixture_procedure_occurrence_ids.sql"
      case "$scenario" in
        missing) echo 'DELETE FROM `_SESSION.src_chartevents` WHERE load_row_id = 1;' ;;
        duplicate) echo 'INSERT INTO `_SESSION.src_chartevents` SELECT * FROM `_SESSION.src_chartevents` WHERE load_row_id = 1;' ;;
      esac
      awk '/^CREATE OR REPLACE TABLE @etl_project\.@etl_dataset\.procedure_occurrence$/ {exit} /^CREATE TEMP TABLE `_SESSION.procedure_occurrence_keyed` AS/ {capture=1} capture {print}' "$repo_root/etl/etl/cdm_procedure_occurrence.sql" |
        sed -e 's/`@etl_project\.@etl_dataset`\.obf_id_str/obf_id_str/g' -e 's/@etl_project\.@etl_dataset\./`_SESSION`./g'
    } | bq query --project_id="$project" --use_legacy_sql=false 2>&1
  ); then
    echo "Expected $scenario scenario to fail" >&2
    return 1
  fi
  if ! printf '%s\n' "$result" | tr '\n\r' '  ' | grep -Fq "$expected"; then
    echo "Unexpected error in $scenario scenario: $result" >&2
    return 1
  fi
  echo "$scenario assertion passed"
}

expect_failure missing 'procedure source rows must match staging'
expect_failure duplicate 'procedure source joins must not multiply rows'
expect_failure collision 'procedure_occurrence_id values must be unique'
