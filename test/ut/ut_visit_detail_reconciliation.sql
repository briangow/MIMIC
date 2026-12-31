-- Confirm every unambiguous, documented ED match is recorded and no other match is recorded.
INSERT INTO `@metrics_project`.@metrics_dataset.report_unit_test
WITH candidates AS (
    SELECT
        adm.subject_id,
        adm.hadm_id,
        adm.trace_id AS admission_trace_id,
        transfer.trace_id AS transfer_trace_id,
        transfer.start_datetime,
        transfer.end_datetime
    FROM `@etl_project`.@etl_dataset.lk_admissions_clean adm
    INNER JOIN `@etl_project`.@etl_dataset.src_admissions source_adm
        ON source_adm.subject_id = adm.subject_id
        AND source_adm.hadm_id = adm.hadm_id
        AND source_adm.trace_id = adm.trace_id
    INNER JOIN `@etl_project`.@etl_dataset.lk_transfers_clean transfer
        ON transfer.subject_id = adm.subject_id
        AND transfer.hadm_id = adm.hadm_id
        AND transfer.start_datetime = source_adm.edregtime
        AND LOWER(TRIM(transfer.current_location)) = 'emergency department'
    WHERE adm.is_er_admission
), expected AS (
    SELECT subject_id, hadm_id, admission_trace_id, transfer_trace_id
    FROM candidates c
    WHERE admission_trace_id IS NOT NULL
        AND transfer_trace_id IS NOT NULL
        AND end_datetime > start_datetime
        AND (SELECT COUNT(*) FROM candidates a
             WHERE a.subject_id = c.subject_id AND a.hadm_id = c.hadm_id
                 AND a.admission_trace_id = c.admission_trace_id) = 1
        AND (SELECT COUNT(*) FROM candidates t
             WHERE t.subject_id = c.subject_id AND t.hadm_id = c.hadm_id
                 AND t.transfer_trace_id = c.transfer_trace_id) = 1
), differences AS (
    (SELECT subject_id, hadm_id, admission_trace_id, transfer_trace_id FROM expected
     EXCEPT DISTINCT
     SELECT subject_id, hadm_id, admission_trace_id, transfer_trace_id
     FROM `@etl_project`.@etl_dataset.lk_visit_detail_ed_reconciliation)
    UNION ALL
    (SELECT subject_id, hadm_id, admission_trace_id, transfer_trace_id
     FROM `@etl_project`.@etl_dataset.lk_visit_detail_ed_reconciliation
     EXCEPT DISTINCT
     SELECT subject_id, hadm_id, admission_trace_id, transfer_trace_id FROM expected)
)
SELECT
    CAST(NULL AS STRING), FORMAT_DATETIME('%Y-%m-%d %X', CURRENT_DATETIME()),
    'lk_visit_detail_ed_reconciliation', 'source consistency', 'ED matches',
    CAST(NULL AS STRING), COUNT(*) = 0
FROM differences
;

-- Each reconciled admission is suppressed and its original transfer detail remains.
INSERT INTO `@metrics_project`.@metrics_dataset.report_unit_test
SELECT
    CAST(NULL AS STRING), FORMAT_DATETIME('%Y-%m-%d %X', CURRENT_DATETIME()),
    'lk_visit_detail_ed_reconciliation', 'source consistency', 'retained detail',
    CAST(NULL AS STRING), COUNTIF(
        admission_detail.trace_id IS NOT NULL
        OR transfer_detail.trace_id IS NULL
        OR transfer_detail.visit_detail_id IS DISTINCT FROM matched.visit_detail_id
        OR transfer_detail.start_datetime IS DISTINCT FROM matched.start_datetime
        OR transfer_detail.end_datetime IS DISTINCT FROM matched.end_datetime
    ) = 0
FROM `@etl_project`.@etl_dataset.lk_visit_detail_ed_reconciliation matched
LEFT JOIN `@etl_project`.@etl_dataset.lk_visit_detail_clean admission_detail
    ON admission_detail.unit_id = 'admissions'
    AND admission_detail.trace_id = matched.admission_trace_id
    AND admission_detail.subject_id = matched.subject_id
    AND admission_detail.hadm_id = matched.hadm_id
LEFT JOIN `@etl_project`.@etl_dataset.lk_visit_detail_clean transfer_detail
    ON transfer_detail.unit_id = 'transfers'
    AND transfer_detail.trace_id = matched.transfer_trace_id
    AND transfer_detail.subject_id = matched.subject_id
    AND transfer_detail.hadm_id = matched.hadm_id
;

-- Invalid service intervals remain in the lookup but must not appear in the CDM.
INSERT INTO `@metrics_project`.@metrics_dataset.report_unit_test
SELECT
    CAST(NULL AS STRING), FORMAT_DATETIME('%Y-%m-%d %X', CURRENT_DATETIME()),
    'visit_detail', 'data quality', 'negative service intervals',
    CAST(NULL AS STRING), COUNTIF(
        unit_id = 'visit_detail.services'
        AND visit_detail_end_datetime < visit_detail_start_datetime
    ) = 0
FROM `@etl_project`.@etl_dataset.visit_detail
;

-- Suppressing an invalid service must not leave a dangling preceding-detail reference.
INSERT INTO `@metrics_project`.@metrics_dataset.report_unit_test
SELECT
    CAST(NULL AS STRING), FORMAT_DATETIME('%Y-%m-%d %X', CURRENT_DATETIME()),
    'visit_detail', 'referential integrity', 'preceding_visit_detail_id',
    CAST(NULL AS STRING), COUNTIF(prior.visit_detail_id IS NULL) = 0
FROM `@etl_project`.@etl_dataset.visit_detail detail
LEFT JOIN `@etl_project`.@etl_dataset.visit_detail prior
    ON prior.visit_detail_id = detail.preceding_visit_detail_id
WHERE detail.preceding_visit_detail_id IS NOT NULL
;
