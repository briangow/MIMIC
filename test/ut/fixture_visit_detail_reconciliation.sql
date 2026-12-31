-- Run with ut_visit_detail_reconciliation.sh, which inserts the production SQL at the marker.
CREATE TEMP FUNCTION obf_id_str(value STRING, bits INT64) AS (FARM_FINGERPRINT(value));
CREATE TEMP TABLE lk_admissions_clean AS
SELECT n AS subject_id, n AS hadm_id, DATETIME '2025-01-01 08:00:00' AS start_datetime,
    DATETIME '2025-01-01 20:00:00' AS end_datetime, n != 9 AS is_er_admission, 'admissions' AS unit_id, 'admissions' AS load_table_id,
    n AS load_row_id, CONCAT('a', CAST(n AS STRING)) AS trace_id, 'EW EMER.' AS admission_type
FROM UNNEST(GENERATE_ARRAY(1, 12)) n
UNION ALL
SELECT 10, 10, DATETIME '2025-01-01 08:00:00', DATETIME '2025-01-01 20:00:00', TRUE, 'admissions', 'admissions', 99, 'a10b', 'EW EMER.'
UNION ALL
SELECT n, n, DATETIME '2025-01-01 23:00:00', DATETIME '2025-01-02 10:00:00', TRUE, 'admissions', 'admissions', n, CONCAT('a', CAST(n AS STRING)), 'EW EMER.'
FROM UNNEST(GENERATE_ARRAY(13, 16)) n;

CREATE TEMP TABLE src_admissions AS
SELECT subject_id, hadm_id, trace_id,
    CASE WHEN subject_id = 11 THEN DATETIME '2025-01-01 09:00:00'
         WHEN subject_id IN (13, 14) THEN DATETIME '2025-01-02 01:00:00'
         WHEN subject_id = 15 THEN DATETIME '2025-01-02 11:00:00'
         WHEN subject_id = 16 THEN CAST(NULL AS DATETIME)
         ELSE start_datetime END AS edregtime,
    CASE WHEN subject_id = 2 THEN DATETIME '2025-01-01 10:30:00'
         WHEN subject_id = 3 THEN DATETIME '2025-01-01 21:00:00'
         WHEN subject_id = 4 THEN DATETIME '2025-01-01 07:00:00'
         WHEN subject_id = 13 THEN DATETIME '2025-01-02 03:00:00'
         WHEN subject_id = 14 THEN DATETIME '2025-01-02 00:00:00'
         WHEN subject_id = 15 THEN DATETIME '2025-01-02 12:00:00'
         ELSE CAST(NULL AS DATETIME) END AS edouttime
FROM lk_admissions_clean;

CREATE TEMP TABLE lk_transfers_clean AS
SELECT subject_id, hadm_id, start_datetime,
    CAST(start_datetime AS DATE) AS date_id, end_datetime, current_location,
    'transfers' AS unit_id, 'transfers' AS load_table_id, subject_id AS load_row_id, trace_id
FROM UNNEST([
    STRUCT(1 AS subject_id, 1 AS hadm_id, DATETIME '2025-01-01 08:00:00' AS start_datetime, DATETIME '2025-01-01 11:00:00' AS end_datetime, ' Emergency Department ' AS current_location, 't1' AS trace_id),
    (2, 2, DATETIME '2025-01-01 08:00:00', DATETIME '2025-01-01 11:00:00', 'Emergency Department', 't2a'),
    (2, 2, DATETIME '2025-01-01 08:00:00', NULL, 'Emergency Department', 't2b'),
    (30, 3, DATETIME '2025-01-01 08:00:00', DATETIME '2025-01-01 11:00:00', 'Emergency Department', 't3'),
    (4, 40, DATETIME '2025-01-01 08:00:00', DATETIME '2025-01-01 11:00:00', 'Emergency Department', 't4'),
    (5, 5, DATETIME '2025-01-01 08:00:00', DATETIME '2025-01-01 11:00:00', 'Ward', 't5'),
    (6, 6, DATETIME '2025-01-01 09:00:00', DATETIME '2025-01-01 11:00:00', 'Emergency Department', 't6'),
    (7, 7, DATETIME '2025-01-01 08:00:00', NULL, 'Emergency Department', 't7'),
    (8, 8, DATETIME '2025-01-01 08:00:00', DATETIME '2025-01-01 08:00:00', 'Emergency Department', 't8'),
    (9, 9, DATETIME '2025-01-01 08:00:00', DATETIME '2025-01-01 11:00:00', 'Emergency Department', 't9'),
    (10, 10, DATETIME '2025-01-01 08:00:00', DATETIME '2025-01-01 11:00:00', 'Emergency Department', 't10'),
    (11, 11, DATETIME '2025-01-01 09:00:00', DATETIME '2025-01-01 11:00:00', 'Emergency Department', 't11'),
    (12, 12, DATETIME '2025-01-01 08:00:00', DATETIME '2025-01-01 07:00:00', 'Emergency Department', 't12')
]);

CREATE TEMP TABLE lk_services_clean AS
SELECT 1 AS subject_id, 1 AS hadm_id, DATETIME '2025-01-01 10:00:00' AS start_datetime,
    DATETIME '2025-01-01 11:00:00' AS end_datetime, 'MED' AS curr_service,
    'SURG' AS prev_service, 'SURG' AS lag_service, 'services' AS unit_id,
    'services' AS load_table_id, 1 AS load_row_id, 's1' AS trace_id
UNION ALL
SELECT 2, 2, DATETIME '2025-01-01 10:00:00', NULL, NULL, 'SURG', 'SURG',
    'services', 'services', 2, 's2';

DELETE FROM src_admissions WHERE subject_id = 16;

-- RUN PRODUCTION SQL HERE

ASSERT (SELECT COUNT(*) = 2 FROM lk_visit_detail_ed_reconciliation) AS 'Only one-to-one valid matches are reconciled, including earlier admissions';
ASSERT (SELECT COUNT(*) = 1 FROM lk_visit_detail_ed_reconciliation
    WHERE admission_trace_id = 'a1' AND transfer_trace_id = 't1'
    AND visit_detail_id = obf_id_str('t1', 32)) AS 'Both source traces and retained detail ID are recorded';
ASSERT (SELECT COUNT(*) = 1 FROM lk_visit_detail_ed_reconciliation
    WHERE admission_trace_id = 'a11' AND transfer_trace_id = 't11') AS 'Earlier hospital admission is reconciled at ED registration';
ASSERT (SELECT COUNT(*) = 1 FROM lk_visit_detail_clean
    WHERE unit_id = 'transfers' AND trace_id = 't1'
        AND current_location = ' Emergency Department '
        AND start_datetime = DATETIME '2025-01-01 08:00:00'
        AND end_datetime = DATETIME '2025-01-01 11:00:00') AS 'The transfer interval and care unit are retained';
ASSERT (SELECT COUNT(*) = 0 FROM lk_visit_detail_clean WHERE unit_id = 'admissions' AND trace_id = 'a1') AS 'Matched admission detail is suppressed';
ASSERT (SELECT COUNT(*) = 14 FROM lk_visit_detail_clean WHERE unit_id = 'admissions') AS 'Every unmatched or ambiguous ER admission detail is retained';
ASSERT (SELECT start_datetime = DATETIME '2025-01-02 01:00:00' AND date_id = DATE '2025-01-02' AND end_datetime = DATETIME '2025-01-02 03:00:00' FROM lk_visit_detail_clean WHERE trace_id = 'a13') AS 'Unmatched registration and departure shift the detail date';
ASSERT (SELECT start_datetime = DATETIME '2025-01-02 01:00:00' AND end_datetime IS NULL FROM lk_visit_detail_clean WHERE trace_id = 'a14') AS 'Invalid departure uses fallback';
ASSERT (SELECT COUNT(*) = 2 AND COUNTIF(start_datetime = DATETIME '2025-01-01 23:00:00' AND end_datetime IS NULL) = 2 FROM lk_visit_detail_clean WHERE trace_id IN ('a15', 'a16')) AS 'Invalid registration and missing source row retain the admission';
ASSERT (SELECT end_datetime = DATETIME '2025-01-01 10:30:00' FROM lk_visit_detail_clean WHERE trace_id = 'a2') AS 'A valid unmatched ED departure is retained';
ASSERT (SELECT COUNT(*) = 2 AND COUNTIF(end_datetime IS NULL) = 2 FROM lk_visit_detail_clean WHERE trace_id IN ('a3', 'a4')) AS 'Invalid or out-of-visit ED departures fall back';
ASSERT (SELECT COUNT(*) = 2 FROM lk_visit_detail_clean WHERE unit_id = 'admissions' AND hadm_id = 10) AS 'Multiple admission candidates remain';
ASSERT (SELECT COUNT(*) = 13 FROM lk_visit_detail_clean WHERE unit_id = 'transfers') AS 'All transfer details remain';
ASSERT (SELECT COUNTIF(source_value IS DISTINCT FROM current_location) = 0
    FROM lk_visit_detail_clean WHERE unit_id IN ('transfers', 'admissions', 'services')) AS 'Source values preserve source text including nulls';
ASSERT (SELECT COUNT(*) = 2 AND COUNTIF(source_value = 'MED') = 1 AND COUNTIF(source_value IS NULL) = 1
    FROM lk_visit_detail_clean WHERE unit_id = 'services') AS 'Service text and missing values are retained';
