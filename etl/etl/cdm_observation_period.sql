-- -------------------------------------------------------------------
-- @2020, Odysseus Data Services, Inc. All rights reserved
-- MIMIC IV CDM Conversion
-- -------------------------------------------------------------------
-- -------------------------------------------------------------------
-- Populate observation_period table
-- 
-- Dependencies: run after 
--      visit_occurrence and visit_detail
--      all event tables
--      death
-- -------------------------------------------------------------------

-- -------------------------------------------------------------------
-- Known issues / Open points:
--
-- TRUNCATE TABLE is not supported, organize create or replace
-- -------------------------------------------------------------------


-- -------------------------------------------------------------------
-- tmp_observation_period_clean
-- -------------------------------------------------------------------

CREATE OR REPLACE TABLE @etl_project.@etl_dataset.tmp_observation_period_clean AS
SELECT
    src.person_id               AS person_id,
    MIN(src.visit_start_date)   AS start_date,
    MAX(src.visit_end_date)     AS end_date,
    src.unit_id                 AS unit_id
FROM
    @etl_project.@etl_dataset.visit_occurrence src
GROUP BY
    src.person_id, src.unit_id
;

INSERT INTO @etl_project.@etl_dataset.tmp_observation_period_clean
SELECT
    src.person_id                    AS person_id,
    MIN(src.visit_detail_start_date) AS start_date,
    MAX(src.visit_detail_end_date)   AS end_date,
    src.unit_id                      AS unit_id
FROM
    @etl_project.@etl_dataset.visit_detail src
GROUP BY
    src.person_id, src.unit_id
;

INSERT INTO @etl_project.@etl_dataset.tmp_observation_period_clean
SELECT
    src.person_id               AS person_id,
    MIN(src.condition_start_date)   AS start_date,
    MAX(src.condition_end_date)     AS end_date,
    src.unit_id                 AS unit_id
FROM
    @etl_project.@etl_dataset.condition_occurrence src
GROUP BY
    src.person_id, src.unit_id
;

INSERT INTO @etl_project.@etl_dataset.tmp_observation_period_clean
SELECT
    src.person_id               AS person_id,
    MIN(src.procedure_date)   AS start_date,
    MAX(src.procedure_date)     AS end_date,
    src.unit_id                 AS unit_id
FROM
    @etl_project.@etl_dataset.procedure_occurrence src
GROUP BY
    src.person_id, src.unit_id
;

INSERT INTO @etl_project.@etl_dataset.tmp_observation_period_clean
SELECT
    src.person_id               AS person_id,
    MIN(src.drug_exposure_start_date)   AS start_date,
    MAX(src.drug_exposure_end_date)     AS end_date,
    src.unit_id                 AS unit_id
FROM
    @etl_project.@etl_dataset.drug_exposure src
GROUP BY
    src.person_id, src.unit_id
;

INSERT INTO @etl_project.@etl_dataset.tmp_observation_period_clean
SELECT
    src.person_id               AS person_id,
    MIN(src.device_exposure_start_date)   AS start_date,
    MAX(src.device_exposure_end_date)     AS end_date,
    src.unit_id                 AS unit_id
FROM
    @etl_project.@etl_dataset.device_exposure src
GROUP BY
    src.person_id, src.unit_id
;

INSERT INTO @etl_project.@etl_dataset.tmp_observation_period_clean
SELECT
    src.person_id               AS person_id,
    MIN(src.measurement_date)   AS start_date,
    MAX(src.measurement_date)     AS end_date,
    src.unit_id                 AS unit_id
FROM
    @etl_project.@etl_dataset.measurement src
GROUP BY
    src.person_id, src.unit_id
;

INSERT INTO @etl_project.@etl_dataset.tmp_observation_period_clean
SELECT
    src.person_id               AS person_id,
    MIN(src.specimen_date)   AS start_date,
    MAX(src.specimen_date)     AS end_date,
    src.unit_id                 AS unit_id
FROM
    @etl_project.@etl_dataset.specimen src
GROUP BY
    src.person_id, src.unit_id
;

INSERT INTO @etl_project.@etl_dataset.tmp_observation_period_clean
SELECT
    src.person_id               AS person_id,
    MIN(src.observation_date)   AS start_date,
    MAX(src.observation_date)     AS end_date,
    src.unit_id                 AS unit_id
FROM
    @etl_project.@etl_dataset.observation src
GROUP BY
    src.person_id, src.unit_id
;

INSERT INTO @etl_project.@etl_dataset.tmp_observation_period_clean
SELECT
    src.person_id               AS person_id,
    MIN(src.death_date)         AS start_date,
    MAX(src.death_date)         AS end_date,
    src.unit_id                 AS unit_id
FROM
    @etl_project.@etl_dataset.death src
GROUP BY
    src.person_id, src.unit_id
;


-- -------------------------------------------------------------------
-- tmp_observation_period
-- -------------------------------------------------------------------

CREATE OR REPLACE TABLE @etl_project.@etl_dataset.tmp_observation_period AS
SELECT
    src.person_id               AS person_id,
    MIN(src.start_date)   AS start_date,
    MAX(src.end_date)     AS end_date,
    src.unit_id                 AS unit_id
FROM
    @etl_project.@etl_dataset.tmp_observation_period_clean src
GROUP BY
    src.person_id, src.unit_id
;

-- -------------------------------------------------------------------
-- observation_period
-- -------------------------------------------------------------------

--HINT DISTRIBUTE_ON_KEY(person_id)
CREATE OR REPLACE TABLE @etl_project.@etl_dataset.observation_period
(
    observation_period_id             INT64   not null ,
    person_id                         INT64   not null ,
    observation_period_start_date     DATE    not null ,
    observation_period_end_date       DATE    not null ,
    period_type_concept_id            INT64   not null ,
    -- 
    unit_id                       STRING,
    load_table_id                 STRING,
    load_row_id                   INT64,
    trace_id                      STRING
)
;

INSERT INTO @etl_project.@etl_dataset.observation_period
WITH boundaries AS (
    SELECT
        src.person_id,
        MIN(src.start_date) AS start_date,
        MAX(src.end_date) AS end_date
    FROM @etl_project.@etl_dataset.tmp_observation_period src
    GROUP BY src.person_id
), death_dates AS (
    SELECT person_id, MIN(death_date) AS death_date
    FROM @etl_project.@etl_dataset.death
    GROUP BY person_id
), periods AS (
    SELECT
        src.person_id,
        src.start_date,
        COALESCE(death_dates.death_date, src.end_date) AS end_date
    FROM boundaries src
    LEFT JOIN death_dates ON src.person_id = death_dates.person_id
)
SELECT
    `@etl_project.@etl_dataset`.obf_id_str(CONCAT(
        CAST(src.person_id AS STRING), '|',
        CAST(src.start_date AS STRING), '|',
        CAST(src.end_date AS STRING)
    ), 32)                                      AS observation_period_id,
    src.person_id                               AS person_id,
    src.start_date                              AS observation_period_start_date,
    src.end_date                                AS observation_period_end_date,
    32828                                       AS period_type_concept_id,  -- 32828    OMOP4976901 EHR episode record
    'observation_period'                        AS unit_id,
    'event tables'                              AS load_table_id,
    0                                           AS load_row_id,
    CAST(NULL AS STRING)                        AS trace_id
FROM periods src
;

-- -------------------------------------------------------------------
-- cleanup
-- -------------------------------------------------------------------

-- DROP TABLE IF EXISTS @etl_project.@etl_dataset.tmp_observation_period_clean;
-- DROP TABLE IF EXISTS @etl_project.@etl_dataset.tmp_observation_period;
