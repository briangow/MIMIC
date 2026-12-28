-- Check source values for admission, DRG, and input-event observations after a rebuild.
INSERT INTO `@metrics_project`.@metrics_dataset.report_unit_test
SELECT
    CAST(NULL AS STRING) AS report_id,
    FORMAT_DATETIME('%Y-%m-%d %X', CURRENT_DATETIME()) AS report_starttime,
    'observation' AS table_id,
    'observation source value' AS test_type,
    unit_id AS field_name,
    CAST(NULL AS STRING) AS criteria_json,
    COUNTIF(value_source_value IS DISTINCT FROM CASE
        WHEN unit_id = 'observation.drug.inputevents' THEN CAST(value_as_number AS STRING)
        ELSE value_as_string
    END) = 0 AS test_passed
FROM `@etl_project`.@etl_dataset.observation
WHERE unit_id IN ('observation.admissions.insurance', 'observation.admissions.marital_status',
                  'observation.admissions.language', 'observation.drgcodes.description',
                  'observation.drug.inputevents')
GROUP BY unit_id
;
