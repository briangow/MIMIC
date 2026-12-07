-- Validate visit source values against the staged visits.
INSERT INTO `@metrics_project`.@metrics_dataset.report_unit_test
SELECT
    CAST(NULL AS STRING) AS report_id,
    FORMAT_DATETIME('%Y-%m-%d %X', CURRENT_DATETIME()) AS report_starttime,
    'visit_occurrence' AS table_id,
    'source consistency' AS test_type,
    'visit_source_value' AS field_name,
    CAST(NULL AS STRING) AS criteria_json,
    COUNT(*) > 0 AND COUNTIF(
        src.visit_occurrence_id IS NULL
        OR vis.visit_source_value IS DISTINCT FROM src.admission_type
    ) = 0 AS test_passed
FROM `@etl_project`.@etl_dataset.visit_occurrence vis
LEFT JOIN `@etl_project`.@etl_dataset.lk_visit_clean src
    ON vis.visit_occurrence_id = src.visit_occurrence_id
;

INSERT INTO `@metrics_project`.@metrics_dataset.report_unit_test
SELECT
    CAST(NULL AS STRING) AS report_id,
    FORMAT_DATETIME('%Y-%m-%d %X', CURRENT_DATETIME()) AS report_starttime,
    'visit_occurrence' AS table_id,
    'source consistency' AS test_type,
    'visit_source_concept_id' AS field_name,
    CAST(NULL AS STRING) AS criteria_json,
    COUNT(*) > 0 AND COUNTIF(
        src.visit_occurrence_id IS NULL
        OR vis.visit_source_concept_id IS DISTINCT FROM COALESCE(lvc.source_concept_id, 0)
    ) = 0 AS test_passed
FROM `@etl_project`.@etl_dataset.visit_occurrence vis
LEFT JOIN `@etl_project`.@etl_dataset.lk_visit_clean src
    ON vis.visit_occurrence_id = src.visit_occurrence_id
LEFT JOIN `@etl_project`.@etl_dataset.lk_visit_concept lvc
    ON lvc.source_code = src.admission_type
;

INSERT INTO `@metrics_project`.@metrics_dataset.report_unit_test
SELECT
    CAST(NULL AS STRING) AS report_id,
    FORMAT_DATETIME('%Y-%m-%d %X', CURRENT_DATETIME()) AS report_starttime,
    'lk_visit_clean' AS table_id,
    'unique' AS test_type,
    'hadm_id' AS field_name,
    CAST(NULL AS STRING) AS criteria_json,
    COUNT(hadm_id) = COUNT(DISTINCT hadm_id) AS test_passed
FROM `@etl_project`.@etl_dataset.lk_visit_clean
;

INSERT INTO `@metrics_project`.@metrics_dataset.report_unit_test
SELECT
    CAST(NULL AS STRING) AS report_id,
    FORMAT_DATETIME('%Y-%m-%d %X', CURRENT_DATETIME()) AS report_starttime,
    'lk_visit_clean' AS table_id,
    'unique and not null' AS test_type,
    'visit_occurrence_id' AS field_name,
    CAST(NULL AS STRING) AS criteria_json,
    COUNT(*) = COUNT(DISTINCT visit_occurrence_id) AS test_passed
FROM `@etl_project`.@etl_dataset.lk_visit_clean
;
