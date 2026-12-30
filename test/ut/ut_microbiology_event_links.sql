-- Check microbiology event-field metadata and same-person episode targets after a rebuild.
INSERT INTO `@metrics_project`.@metrics_dataset.report_unit_test
WITH linked_events AS (
    SELECT 'measurement' AS table_id, person_id, measurement_event_id AS event_id,
           meas_event_field_concept_id AS field_concept_id
    FROM `@etl_project`.@etl_dataset.measurement
    WHERE unit_id = 'measurement.micro.test'
    UNION ALL
    SELECT 'observation', person_id, observation_event_id, obs_event_field_concept_id
    FROM `@etl_project`.@etl_dataset.observation
    WHERE unit_id = 'observation.micro.organism'
), episode_keys AS (
    SELECT episode_id, MIN(person_id) AS person_id, COUNT(*) AS key_count
    FROM `@etl_project`.@etl_dataset.episode
    GROUP BY episode_id
)
SELECT
    CAST(NULL AS STRING) AS report_id,
    FORMAT_DATETIME('%Y-%m-%d %X', CURRENT_DATETIME()) AS report_starttime,
    e.table_id,
    'microbiology episode link' AS test_type,
    'event_id and field_concept_id' AS field_name,
    CAST(NULL AS STRING) AS criteria_json,
    COUNTIF(e.event_id IS NULL OR e.field_concept_id IS DISTINCT FROM 798885
        OR ep.key_count IS DISTINCT FROM 1) = 0 AS test_passed
FROM linked_events e
LEFT JOIN episode_keys ep ON e.event_id = ep.episode_id AND e.person_id = ep.person_id
GROUP BY e.table_id
;

-- Check optional AST-to-organism pointers against the same person's organism observation.
INSERT INTO `@metrics_project`.@metrics_dataset.report_unit_test
WITH ast_events AS (
    SELECT 'measurement' AS table_id, person_id, measurement_event_id AS event_id,
           meas_event_field_concept_id AS field_concept_id
    FROM `@etl_project`.@etl_dataset.measurement
    WHERE unit_id = 'measurement.micro.ast_measurement'
    UNION ALL
    SELECT 'observation', person_id, observation_event_id, obs_event_field_concept_id
    FROM `@etl_project`.@etl_dataset.observation
    WHERE unit_id = 'observation.micro.antibiotics'
), organism_keys AS (
    SELECT observation_id, person_id, COUNT(*) AS key_count
    FROM `@etl_project`.@etl_dataset.observation
    WHERE unit_id = 'observation.micro.organism'
    GROUP BY observation_id, person_id
)
SELECT
    CAST(NULL AS STRING), FORMAT_DATETIME('%Y-%m-%d %X', CURRENT_DATETIME()),
    e.table_id, 'microbiology organism link', 'event_id and field_concept_id',
    CAST(NULL AS STRING),
    COUNTIF((e.event_id IS NULL AND e.field_concept_id IS NOT NULL)
        OR (e.event_id IS NOT NULL AND (e.field_concept_id IS DISTINCT FROM 1147165
            OR o.key_count IS DISTINCT FROM 1))) = 0
FROM ast_events e
LEFT JOIN organism_keys o ON e.event_id = o.observation_id AND e.person_id = o.person_id
GROUP BY e.table_id
;

-- Check each episode-event field concept and its same-person target.
INSERT INTO `@metrics_project`.@metrics_dataset.report_unit_test
WITH episode_keys AS (
    SELECT episode_id, MIN(person_id) AS person_id, COUNT(*) AS key_count
    FROM `@etl_project`.@etl_dataset.episode
    GROUP BY episode_id
), target_keys AS (
    SELECT 'episode_event.micro.specimen' AS unit_id, specimen_id AS event_id, person_id
    FROM `@etl_project`.@etl_dataset.specimen
    UNION ALL
    SELECT 'episode_event.micro.organism_observation', observation_id, person_id
    FROM `@etl_project`.@etl_dataset.observation
    WHERE unit_id = 'observation.micro.organism'
    UNION ALL
    SELECT 'episode_event.micro.ast_observation', observation_id, person_id
    FROM `@etl_project`.@etl_dataset.observation
    WHERE unit_id = 'observation.micro.antibiotics'
    UNION ALL
    SELECT 'episode_event.micro.ast_measurement', measurement_id, person_id
    FROM `@etl_project`.@etl_dataset.measurement
    WHERE unit_id = 'measurement.micro.ast_measurement'
    UNION ALL
    SELECT 'episode_event.micro.test_measurement', measurement_id, person_id
    FROM `@etl_project`.@etl_dataset.measurement
    WHERE unit_id = 'measurement.micro.test'
), target_counts AS (
    SELECT unit_id, event_id, person_id, COUNT(*) AS key_count
    FROM target_keys
    GROUP BY unit_id, event_id, person_id
)
SELECT
    CAST(NULL AS STRING) AS report_id,
    FORMAT_DATETIME('%Y-%m-%d %X', CURRENT_DATETIME()) AS report_starttime,
    'episode_event' AS table_id,
    'microbiology target links' AS test_type,
    'event_id and episode_event_field_concept_id' AS field_name,
    CAST(NULL AS STRING) AS criteria_json,
    COUNTIF(ep.key_count IS DISTINCT FROM 1 OR target.key_count IS DISTINCT FROM 1
        OR ee.episode_event_field_concept_id IS DISTINCT FROM CASE ee.unit_id
            WHEN 'episode_event.micro.specimen' THEN 1147049
            WHEN 'episode_event.micro.organism_observation' THEN 1147165
            WHEN 'episode_event.micro.ast_observation' THEN 1147165
            WHEN 'episode_event.micro.ast_measurement' THEN 1147138
            WHEN 'episode_event.micro.test_measurement' THEN 1147138
        END) = 0 AS test_passed
FROM `@etl_project`.@etl_dataset.episode_event ee
LEFT JOIN episode_keys ep ON ee.episode_id = ep.episode_id
LEFT JOIN target_counts target
    ON ee.unit_id = target.unit_id AND ee.event_id = target.event_id AND ep.person_id = target.person_id
WHERE ee.unit_id IN ('episode_event.micro.specimen', 'episode_event.micro.organism_observation',
                     'episode_event.micro.ast_observation', 'episode_event.micro.ast_measurement',
                     'episode_event.micro.test_measurement')
;
