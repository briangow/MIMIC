#!/usr/bin/env bash
set -euo pipefail

project=${1:-lcp-internal}
repo_root=$(cd "$(dirname "$0")/../.." && pwd)

{
  cat <<'SQL'
CREATE TEMP TABLE cases AS
SELECT * FROM UNNEST([
  STRUCT('adjacent' AS trace_id, 1 AS id, 0 AS offset_days, 1 AS copies),
  ('terminal', 2, 0, 1), ('service_end', 3, 0, 1),
  ('overlap', 4, 0, 1), ('null_unit', 5, 0, 1),
  ('shift_forward', 6, 2, 1), ('shift_backward', 7, -3, 1),
  ('duplicate_mapping', 8, 0, 2), ('before_start', 9, 0, 1),
  ('transfer_start', 10, 0, 1), ('cross_domain', 11, 0, 1),
  ('missing_shift', 12, CAST(NULL AS INT64), 1)
]);
CREATE TEMP TABLE person AS
SELECT id AS person_id, CAST(id AS STRING) AS person_source_value FROM cases;
CREATE TEMP TABLE lk_visit_clean AS
SELECT id AS hadm_id, id AS visit_occurrence_id FROM cases;
CREATE TEMP TABLE visit_occurrence AS
SELECT id AS visit_occurrence_id FROM cases;
CREATE TEMP TABLE person_date_shift_lookup AS
SELECT id AS person_id, offset_days FROM cases WHERE offset_days IS NOT NULL;
CREATE TEMP TABLE visit_detail AS
SELECT d.detail_id AS visit_detail_id, c.id AS person_id, c.id AS visit_occurrence_id,
  DATETIME_ADD(DATETIME '2025-01-01 10:00:00', INTERVAL (d.start_hour + 24 * COALESCE(c.offset_days, 0)) HOUR) AS visit_detail_start_datetime,
  DATETIME_ADD(DATETIME '2025-01-01 10:00:00', INTERVAL (d.end_hour + 24 * COALESCE(c.offset_days, 0)) HOUR) AS visit_detail_end_datetime,
  d.unit_id
FROM cases c
JOIN UNNEST([
  STRUCT(1 AS id, 101 AS detail_id, 0 AS start_hour, 1 AS end_hour, 'visit_detail.transfers' AS unit_id),
  (1, 102, 1, 2, 'visit_detail.transfers'),
  (2, 201, 0, 1, 'visit_detail.transfers'),
  (3, 301, 0, 1, 'visit_detail.services'),
  (4, 401, 0, 2, 'visit_detail.services'),
  (4, 402, 0, 2, 'visit_detail.transfers'),
  (5, 501, 0, 1, CAST(NULL AS STRING)),
  (6, 601, 0, 1, 'visit_detail.transfers'),
  (6, 602, 1, 2, 'visit_detail.transfers'),
  (7, 701, 0, 1, 'visit_detail.transfers'),
  (7, 702, 1, 2, 'visit_detail.transfers'),
  (8, 801, 0, 2, 'visit_detail.transfers'),
  (9, 901, 0, 2, 'visit_detail.transfers'),
  (10, 1001, 0, 2, 'visit_detail.transfers'),
  (11, 1101, 0, 2, 'visit_detail.transfers'),
  (12, 1201, 0, 2, 'visit_detail.transfers')
]) d ON d.id = c.id;
CREATE TEMP TABLE expected AS
SELECT * FROM UNNEST([
  STRUCT('adjacent' AS trace_id, 102 AS visit_detail_id, 1 AS row_num, 1 AS match_count),
  ('service_end', 301, 1, 1),
  ('overlap', 401, 1, 2), ('overlap', 402, 2, 2),
  ('null_unit', 501, 1, 1),
  ('shift_forward', 602, 1, 1), ('shift_backward', 702, 1, 1),
  ('duplicate_mapping', 801, 1, 2), ('duplicate_mapping', 801, 2, 2),
  ('transfer_start', 1001, 1, 1)
]);
SQL
  for spec in 'drug_exposure:Drug' 'device_exposure:Device' 'measurement:Measurement' 'observation:Observation' 'procedure_occurrence:Procedure'; do
    script=${spec%%:*}
    domain=${spec#*:}
    cat <<SQL
CREATE OR REPLACE TEMP TABLE lk_inputevents_mapped AS
SELECT c.trace_id, c.id AS subject_id, c.id AS hadm_id,
  DATETIME_ADD(DATETIME '2025-01-01 10:00:00',
    INTERVAL CASE WHEN c.trace_id = 'before_start' THEN -1
                  WHEN c.trace_id = 'transfer_start' THEN 0 ELSE 1 END HOUR) AS start_datetime,
  IF(c.trace_id = 'cross_domain', 'Other', '$domain') AS target_domain_id
FROM cases c, UNNEST(GENERATE_ARRAY(1, c.copies)) copy_number;
CREATE OR REPLACE TEMP TABLE actual AS
SQL
    awk '
      /^WITH inputevents_visit_detail_match AS \(/ { capture = 1; found++ }
      capture { print }
      capture && /^\)/ { closed = 1; exit }
      END { if (found != 1 || !closed) { print "Failed to extract inputevents_visit_detail_match" > "/dev/stderr"; exit 1 } }
    ' "$repo_root/etl/etl/cdm_${script}.sql" |
      sed -e 's/`@etl_project`\.@etl_dataset\./`_SESSION`./g' \
          -e 's/@etl_project\.@etl_dataset\./`_SESSION`./g'
    cat <<SQL
SELECT trace_id, visit_detail_id, row_num, match_count FROM inputevents_visit_detail_match;
CREATE OR REPLACE TEMP TABLE expected_current AS
SELECT * FROM expected
$(if [[ $script == drug_exposure ]]; then echo "UNION ALL SELECT 'cross_domain', 1101, 1, 1"; fi);
ASSERT (SELECT COUNT(*) FROM actual) = (SELECT COUNT(*) FROM expected_current)
  AND NOT EXISTS (SELECT * FROM actual EXCEPT DISTINCT SELECT * FROM expected_current)
  AND NOT EXISTS (SELECT * FROM expected_current EXCEPT DISTINCT SELECT * FROM actual)
  AS '$script: unexpected production CTE matches, ordering, or match counts';
ASSERT NOT EXISTS (
  SELECT 1 FROM actual WHERE trace_id IN ('overlap', 'duplicate_mapping')
    AND row_num = 1 AND match_count = 1
) AS '$script: ambiguous or duplicate mappings must not resolve to a detail';
SELECT '$script passed' AS result;
SQL
  done
} | bq query --project_id="$project" --use_legacy_sql=false --maximum_bytes_billed=10000000000
