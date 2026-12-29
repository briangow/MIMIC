-- Check the current procedure table rather than the legacy cdm_ prefixed table.
INSERT INTO `@metrics_project`.@metrics_dataset.report_unit_test
SELECT
    CAST(NULL AS STRING) AS report_id,
    FORMAT_DATETIME('%Y-%m-%d %X', CURRENT_DATETIME()) AS report_starttime,
    'procedure_occurrence' AS table_id,
    'unique' AS test_type,
    'procedure_occurrence_id' AS field_name,
    CAST(NULL AS STRING) AS criteria_json,
    COUNT(*) = COUNT(DISTINCT procedure_occurrence_id) AS test_passed
FROM `@etl_project`.@etl_dataset.procedure_occurrence
;
