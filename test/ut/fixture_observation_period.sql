CREATE TEMP FUNCTION obf_id_str(s STRING, n INT64) AS (FARM_FINGERPRINT(s));

CREATE TEMP TABLE visit_occurrence AS
SELECT 1 AS person_id, DATE '2020-01-02' AS visit_start_date, DATE '2020-01-10' AS visit_end_date, 'visit' AS unit_id
UNION ALL SELECT 2, DATE '2020-01-02', DATE '2020-01-12', 'visit'
UNION ALL SELECT 3, DATE '2020-01-02', DATE '2020-01-04', 'visit'
UNION ALL SELECT 6, DATE '2020-01-12', DATE '2020-01-15', 'visit';
CREATE TEMP TABLE visit_detail AS
SELECT 1 AS person_id, DATE '2020-01-01' AS visit_detail_start_date, DATE '2020-01-15' AS visit_detail_end_date, 'detail' AS unit_id
UNION ALL SELECT 2, DATE '2020-01-01', DATE '2020-01-20', 'detail'
UNION ALL SELECT 4, DATE '2020-01-03', DATE '2020-01-05', 'detail';
CREATE TEMP TABLE condition_occurrence AS SELECT 1 AS person_id, DATE '2020-01-02' AS condition_start_date, DATE '2020-01-04' AS condition_end_date, 'condition' AS unit_id FROM UNNEST([1]) WHERE FALSE;
CREATE TEMP TABLE procedure_occurrence AS SELECT 1 AS person_id, DATE '2020-01-02' AS procedure_date, 'procedure' AS unit_id FROM UNNEST([1]) WHERE FALSE;
CREATE TEMP TABLE drug_exposure AS SELECT 1 AS person_id, DATE '2020-01-02' AS drug_exposure_start_date, DATE '2020-01-04' AS drug_exposure_end_date, 'drug' AS unit_id FROM UNNEST([1]) WHERE FALSE;
CREATE TEMP TABLE device_exposure AS SELECT 1 AS person_id, DATE '2020-01-02' AS device_exposure_start_date, DATE '2020-01-04' AS device_exposure_end_date, 'device' AS unit_id FROM UNNEST([1]) WHERE FALSE;
CREATE TEMP TABLE measurement AS SELECT 3 AS person_id, DATE '2020-01-01' AS measurement_date, 'measurement' AS unit_id;
CREATE TEMP TABLE specimen AS SELECT 1 AS person_id, DATE '2020-01-02' AS specimen_date, 'specimen' AS unit_id FROM UNNEST([1]) WHERE FALSE;
CREATE TEMP TABLE observation AS SELECT 1 AS person_id, DATE '2020-01-02' AS observation_date, 'observation' AS unit_id FROM UNNEST([1]) WHERE FALSE;
CREATE TEMP TABLE death AS
SELECT 2 AS person_id, DATE '2020-01-09' AS death_date, 'death' AS unit_id
UNION ALL SELECT 2, DATE '2020-01-08', 'death'
UNION ALL SELECT 2, DATE '2020-01-08', 'death'
UNION ALL SELECT 3, DATE '2020-01-10', 'death'
UNION ALL SELECT 5, DATE '2020-01-07', 'death'
UNION ALL SELECT 6, DATE '2020-01-07', 'death';

-- RUN PRODUCTION SQL HERE

ASSERT (SELECT COUNT(*) = 6 AND COUNT(DISTINCT person_id) = 6 FROM _SESSION.observation_period) AS 'One period per person despite duplicate deaths';
ASSERT (SELECT observation_period_start_date = DATE '2020-01-01' AND observation_period_end_date = DATE '2020-01-15' FROM _SESSION.observation_period WHERE person_id = 1) AS 'Visit detail extends both boundaries without death';
ASSERT (SELECT observation_period_start_date = DATE '2020-01-01' AND observation_period_end_date = DATE '2020-01-08' FROM _SESSION.observation_period WHERE person_id = 2) AS 'Earliest death overrides later events';
ASSERT (SELECT observation_period_start_date = DATE '2020-01-01' AND observation_period_end_date = DATE '2020-01-10' FROM _SESSION.observation_period WHERE person_id = 3) AS 'Measurement sets the start and later death sets the end';
ASSERT (SELECT observation_period_start_date = DATE '2020-01-03' AND observation_period_end_date = DATE '2020-01-05' FROM _SESSION.observation_period WHERE person_id = 4) AS 'Visit detail alone creates a period';
ASSERT (SELECT observation_period_start_date = DATE '2020-01-07' AND observation_period_end_date = DATE '2020-01-07' FROM _SESSION.observation_period WHERE person_id = 5) AS 'Death alone creates a valid period';
ASSERT (SELECT observation_period_start_date = DATE '2020-01-07' AND observation_period_end_date = DATE '2020-01-07' FROM _SESSION.observation_period WHERE person_id = 6) AS 'Events entirely after death do not invert the period';
ASSERT (SELECT COUNT(*) = 1 FROM _SESSION.visit_occurrence WHERE person_id = 6 AND visit_end_date = DATE '2020-01-15') AS 'Post-death events remain unchanged';
ASSERT (SELECT COUNTIF(observation_period_id != obf_id_str(CONCAT(CAST(person_id AS STRING), '|', CAST(observation_period_start_date AS STRING), '|', CAST(observation_period_end_date AS STRING)), 32)) = 0 FROM _SESSION.observation_period) AS 'IDs use the final boundaries';
