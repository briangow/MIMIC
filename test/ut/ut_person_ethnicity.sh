#!/usr/bin/env bash
set -euo pipefail
project=${1:?Usage: bash test/ut/ut_person_ethnicity.sh BILLING_PROJECT}
repo_root=$(cd "$(dirname "$0")/../.." && pwd)
{
  cat <<'SQL'
CREATE TEMP TABLE cases AS
SELECT CAST(NULL AS STRING) AS label, 0 AS expected UNION ALL
SELECT '', 0 UNION ALL
SELECT '  ', 0 UNION ALL
SELECT ' unknown ', 0 UNION ALL
SELECT 'PATIENT DECLINED TO ANSWER', 0 UNION ALL
SELECT 'UNABLE TO OBTAIN', 0 UNION ALL
SELECT 'OTHER', 0 UNION ALL
SELECT 'MULTIPLE RACE/ETHNICITY', 0 UNION ALL
SELECT 'HISPANIC OR LATINO', 38003563 UNION ALL
SELECT 'hispanic/latino - puerto rican', 38003563 UNION ALL
SELECT 'HISPANIC/LATINO - DOMINICAN', 38003563 UNION ALL
SELECT 'WHITE', 0 UNION ALL
SELECT 'BLACK/CAPE VERDEAN', 0;
CREATE TEMP TABLE actual AS
SELECT first_race.label, first_race.expected,
SQL
  awk '/AS race_concept_id,/ {capture=1; next} capture {print; if (/AS ethnicity_concept_id,/) exit}' "$repo_root/etl/etl/cdm_person.sql" |
    sed 's/AS ethnicity_concept_id,/AS ethnicity_concept_id/'
  cat <<'SQL'
FROM (SELECT label, label AS ethnicity_first, expected FROM cases) first_race;
ASSERT (SELECT COUNT(*) FROM actual) = (SELECT COUNT(*) FROM cases)
  AS 'All ethnicity fixtures must be evaluated';
ASSERT NOT EXISTS (SELECT 1 FROM actual WHERE ethnicity_concept_id IS DISTINCT FROM expected)
  AS 'Ethnicity policy did not match the expected classifications';
SQL
} | bq query --project_id="$project" --use_legacy_sql=false
