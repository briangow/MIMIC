-- Check the detail source value against the originating cleaned source row.
INSERT INTO `@metrics_project`.@metrics_dataset.report_unit_test
SELECT
    CAST(NULL AS STRING) AS report_id,
    FORMAT_DATETIME('%Y-%m-%d %X', CURRENT_DATETIME()) AS report_starttime,
    'lk_visit_detail_clean' AS table_id,
    'source consistency' AS test_type,
    'source_value' AS field_name,
    CAST(NULL AS STRING) AS criteria_json,
    COUNT(*) > 0 AND COUNTIF(
        CASE detail.unit_id
            WHEN 'transfers' THEN NOT EXISTS (
                SELECT 1 FROM `@etl_project`.@etl_dataset.lk_transfers_clean src
                WHERE src.trace_id = detail.trace_id
                    AND src.subject_id = detail.subject_id
                    AND src.hadm_id = detail.hadm_id
                    AND src.current_location IS NOT DISTINCT FROM detail.source_value
            )
            WHEN 'admissions' THEN NOT EXISTS (
                SELECT 1 FROM `@etl_project`.@etl_dataset.lk_admissions_clean src
                WHERE src.trace_id = detail.trace_id
                    AND src.subject_id = detail.subject_id
                    AND src.hadm_id = detail.hadm_id
                    AND src.admission_type IS NOT DISTINCT FROM detail.source_value
            )
            WHEN 'services' THEN NOT EXISTS (
                SELECT 1 FROM `@etl_project`.@etl_dataset.lk_services_clean src
                WHERE src.trace_id = detail.trace_id
                    AND src.subject_id = detail.subject_id
                    AND src.hadm_id = detail.hadm_id
                    AND src.curr_service IS NOT DISTINCT FROM detail.source_value
            )
            ELSE TRUE
        END
    ) = 0 AS test_passed
FROM `@etl_project`.@etl_dataset.lk_visit_detail_clean detail
;

-- Check propagation into the final CDM table.
INSERT INTO `@metrics_project`.@metrics_dataset.report_unit_test
SELECT
    CAST(NULL AS STRING) AS report_id,
    FORMAT_DATETIME('%Y-%m-%d %X', CURRENT_DATETIME()) AS report_starttime,
    'visit_detail' AS table_id,
    'source consistency' AS test_type,
    'visit_detail_source_value' AS field_name,
    CAST(NULL AS STRING) AS criteria_json,
    COUNT(*) > 0 AND COUNTIF(
        src.visit_detail_id IS NULL
        OR detail.visit_detail_source_value IS DISTINCT FROM src.source_value
    ) = 0 AS test_passed
FROM `@etl_project`.@etl_dataset.visit_detail detail
LEFT JOIN `@etl_project`.@etl_dataset.lk_visit_detail_prev_next src
    ON src.visit_detail_id = detail.visit_detail_id
;
