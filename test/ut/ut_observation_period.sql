-- Verify that recorded deaths determine the observation-period end.
INSERT INTO `@metrics_project`.@metrics_dataset.report_unit_test
SELECT
    CAST(NULL AS STRING) AS report_id,
    FORMAT_DATETIME('%Y-%m-%d %X', CURRENT_DATETIME()) AS report_starttime,
    'observation_period' AS table_id,
    'death date consistency' AS test_type,
    'observation_period_end_date' AS field_name,
    CAST(NULL AS STRING) AS criteria_json,
    COUNTIF(period.person_id IS NULL
        OR period.observation_period_end_date IS DISTINCT FROM death.death_date) = 0 AS test_passed
FROM (
    SELECT person_id, MIN(death_date) AS death_date
    FROM `@etl_project`.@etl_dataset.death
    WHERE death_date IS NOT NULL
    GROUP BY person_id
) death
LEFT JOIN `@etl_project`.@etl_dataset.observation_period period
    ON period.person_id = death.person_id
;

-- Validate period ordering without requiring post-death events to fall inside it.
INSERT INTO `@metrics_project`.@metrics_dataset.report_unit_test
SELECT
    CAST(NULL AS STRING) AS report_id,
    FORMAT_DATETIME('%Y-%m-%d %X', CURRENT_DATETIME()) AS report_starttime,
    'observation_period' AS table_id,
    'date ordering' AS test_type,
    'observation_period_start_date' AS field_name,
    CAST(NULL AS STRING) AS criteria_json,
    COUNT(*) > 0 AND COUNTIF(observation_period_start_date IS NULL
        OR observation_period_end_date IS NULL
        OR observation_period_start_date > observation_period_end_date) = 0 AS test_passed
FROM `@etl_project`.@etl_dataset.observation_period
;
