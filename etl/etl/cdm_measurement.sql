-- -------------------------------------------------------------------
-- @2020, Odysseus Data Services, Inc. All rights reserved
-- MIMIC IV CDM Conversion
-- -------------------------------------------------------------------
-- -------------------------------------------------------------------
-- Populate measurement table
-- 
-- Dependencies: run after 
--      person.sql,
--      visit_occurrence,
--      visit_detail,
--      cdm_observation.sql (microbiology organism event links),
--          lk_meas_labevents.sql,
--          lk_meas_chartevents,
--          lk_meas_specimen,
--          lk_meas_waveform.sql
-- -------------------------------------------------------------------

-- -------------------------------------------------------------------
-- Known issues / Open points:
--
-- TRUNCATE TABLE is not supported, organize create or replace
--
-- src_labevents: look closer to fields priority and specimen_id
-- src_labevents.value: 
--      investigate if there are formatted values with thousand separators,
--      and if we need to use more complicated parsing.
-- -------------------------------------------------------------------



--HINT DISTRIBUTE_ON_KEY(person_id)
CREATE OR REPLACE TABLE @etl_project.@etl_dataset.measurement
(
    measurement_id                INT64     not null ,
    person_id                     INT64     not null ,
    measurement_concept_id        INT64     not null ,
    measurement_date              DATE      not null ,
    measurement_datetime          DATETIME           ,
    measurement_time              STRING             ,
    measurement_type_concept_id   INT64     not null ,
    operator_concept_id           INT64              ,
    value_as_number               FLOAT64            ,
    value_as_concept_id           INT64              ,
    unit_concept_id               INT64              ,
    range_low                     FLOAT64            ,
    range_high                    FLOAT64            ,
    provider_id                   INT64              ,
    visit_occurrence_id           INT64              ,
    visit_detail_id               INT64              ,
    measurement_source_value      STRING             ,
    measurement_source_concept_id INT64              ,
    unit_source_value             STRING             ,
    value_source_value            STRING             ,
    measurement_event_id          INT64              ,
    meas_event_field_concept_id   INT64              ,
    -- 
    unit_id                       STRING,
    load_table_id                 STRING,
    load_row_id                   INT64,
    trace_id                      STRING  
)
;

-- -------------------------------------------------------------------
-- Rule 1
-- LABS from labevents
-- demo:  115,272 rows from mapped 107,209 rows. Remove duplicates
-- -------------------------------------------------------------------

INSERT INTO @etl_project.@etl_dataset.measurement
SELECT
    src.measurement_id                      AS measurement_id,
    per.person_id                           AS person_id,
    COALESCE(src.target_concept_id, 0)      AS measurement_concept_id,
    DATE_ADD(CAST(src.start_datetime AS DATE), INTERVAL ds.offset_days DAY) AS measurement_date,
    DATETIME_ADD(src.start_datetime, INTERVAL ds.offset_days DAY) AS measurement_datetime,
    CAST(NULL AS STRING)                    AS measurement_time,
    32856                                   AS measurement_type_concept_id, -- OMOP4976929 Lab
    src.operator_concept_id                 AS operator_concept_id,
    CAST(src.value_as_number AS FLOAT64)    AS value_as_number,  -- to move CAST to mapped/clean
    CAST(NULL AS INT64)                     AS value_as_concept_id,
    CAST(NULL AS INT64)                     AS unit_concept_id,
    src.range_low                           AS range_low,
    src.range_high                          AS range_high,
    CAST(NULL AS INT64)                     AS provider_id,
    vis.visit_occurrence_id                 AS visit_occurrence_id,
    CAST(NULL AS INT64)                     AS visit_detail_id,
    src.source_code                         AS measurement_source_value,
    src.source_concept_id                   AS measurement_source_concept_id,
    src.unit_source_value                   AS unit_source_value,
    src.value_source_value                  AS value_source_value,
    CAST(NULL AS INT64)                     AS measurement_event_id,
    CAST(NULL AS INT64)                     AS meas_event_field_concept_id,
    --
    CONCAT('measurement.', src.unit_id)     AS unit_id,
    src.load_table_id               AS load_table_id,
    src.load_row_id                 AS load_row_id,
    src.trace_id                    AS trace_id
FROM  
    @etl_project.@etl_dataset.lk_meas_labevents_mapped src -- 107,209 
INNER JOIN
    @etl_project.@etl_dataset.person per -- 110,849
        ON CAST(src.subject_id AS STRING) = per.person_source_value
INNER JOIN
    @etl_project.@etl_dataset.lk_visit_clean visit_lookup
        ON visit_lookup.hadm_id = src.hadm_id
INNER JOIN
    @etl_project.@etl_dataset.visit_occurrence vis
        ON vis.visit_occurrence_id = visit_lookup.visit_occurrence_id
LEFT JOIN
    @etl_project.@etl_dataset.person_date_shift_lookup ds
        ON per.person_id = ds.person_id
WHERE
    src.target_domain_id = 'Measurement' -- 115,272
;

-- -------------------------------------------------------------------
-- Rule 2
-- chartevents
-- -------------------------------------------------------------------

INSERT INTO @etl_project.@etl_dataset.measurement
SELECT
    src.measurement_id                      AS measurement_id,
    per.person_id                           AS person_id,
    COALESCE(src.target_concept_id, 0)      AS measurement_concept_id,
    DATE_ADD(CAST(src.start_datetime AS DATE), INTERVAL ds.offset_days DAY) AS measurement_date,
    DATETIME_ADD(src.start_datetime, INTERVAL ds.offset_days DAY) AS measurement_datetime,
    CAST(NULL AS STRING)                    AS measurement_time,
    src.type_concept_id                     AS measurement_type_concept_id,
    CAST(NULL AS INT64)                     AS operator_concept_id,
    src.value_as_number                     AS value_as_number,
    src.value_as_concept_id                 AS value_as_concept_id,
    CAST(NULL AS INT64)                     AS unit_concept_id,
    CAST(NULL AS INT64)                     AS range_low,
    CAST(NULL AS INT64)                     AS range_high,
    CAST(NULL AS INT64)                     AS provider_id,
    vis.visit_occurrence_id                 AS visit_occurrence_id,
    CAST(NULL AS INT64)                     AS visit_detail_id,
    src.source_code                         AS measurement_source_value,
    src.source_concept_id                   AS measurement_source_concept_id,
    src.unit_source_value                   AS unit_source_value,
    src.value_source_value                  AS value_source_value,
    CAST(NULL AS INT64)                     AS measurement_event_id,
    CAST(NULL AS INT64)                     AS meas_event_field_concept_id,
    --
    CONCAT('measurement.', src.unit_id)     AS unit_id,
    src.load_table_id               AS load_table_id,
    src.load_row_id                 AS load_row_id,
    src.trace_id                    AS trace_id
FROM  
    @etl_project.@etl_dataset.lk_chartevents_mapped src
INNER JOIN
    @etl_project.@etl_dataset.person per
        ON CAST(src.subject_id AS STRING) = per.person_source_value
INNER JOIN
    @etl_project.@etl_dataset.lk_visit_clean visit_lookup
        ON visit_lookup.hadm_id = src.hadm_id
INNER JOIN
    @etl_project.@etl_dataset.visit_occurrence vis
        ON vis.visit_occurrence_id = visit_lookup.visit_occurrence_id
LEFT JOIN
    @etl_project.@etl_dataset.person_date_shift_lookup ds
        ON per.person_id = ds.person_id
WHERE
    src.target_domain_id = 'Measurement'
;

-- -------------------------------------------------------------------
-- Microbiology - one measurement per mapped source test
-- -------------------------------------------------------------------

INSERT INTO @etl_project.@etl_dataset.measurement
SELECT
    src.measurement_id,
    per.person_id,
    src.target_concept_id AS measurement_concept_id,
    DATE_ADD(CAST(src.start_datetime AS DATE), INTERVAL ds.offset_days DAY) AS measurement_date,
    DATETIME_ADD(src.start_datetime, INTERVAL ds.offset_days DAY) AS measurement_datetime,
    CAST(NULL AS STRING) AS measurement_time,
    src.type_concept_id AS measurement_type_concept_id,
    CAST(NULL AS INT64) AS operator_concept_id,
    CAST(NULL AS FLOAT64) AS value_as_number,
    CAST(NULL AS INT64) AS value_as_concept_id,
    CAST(NULL AS INT64) AS unit_concept_id,
    CAST(NULL AS INT64) AS range_low,
    CAST(NULL AS INT64) AS range_high,
    CAST(NULL AS INT64) AS provider_id,
    vis.visit_occurrence_id,
    CAST(NULL AS INT64) AS visit_detail_id,
    src.source_code AS measurement_source_value,
    src.source_concept_id AS measurement_source_concept_id,
    CAST(NULL AS STRING) AS unit_source_value,
    CAST(NULL AS STRING) AS value_source_value,
    src.episode_id AS measurement_event_id,
    798885 AS meas_event_field_concept_id,
    'measurement.micro.test' AS unit_id,
    src.load_table_id,
    src.load_row_id,
    src.trace_id
FROM @etl_project.@etl_dataset.lk_microbiology_measurement_test src
INNER JOIN @etl_project.@etl_dataset.person per
    ON CAST(src.subject_id AS STRING) = per.person_source_value
INNER JOIN @etl_project.@etl_dataset.lk_visit_clean visit_lookup
    ON visit_lookup.hadm_id = src.hadm_id
INNER JOIN @etl_project.@etl_dataset.visit_occurrence vis
    ON vis.visit_occurrence_id = visit_lookup.visit_occurrence_id
LEFT JOIN @etl_project.@etl_dataset.person_date_shift_lookup ds
    ON per.person_id = ds.person_id
;

-- -------------------------------------------------------------------
-- Rule 3.3
-- Microbiology - AST MIC / dilution measurements (parallel SOP-aligned build)
-- -------------------------------------------------------------------

INSERT INTO @etl_project.@etl_dataset.measurement
SELECT
    src.measurement_id                      AS measurement_id,
    per.person_id                           AS person_id,
    COALESCE(src.target_concept_id, 0)      AS measurement_concept_id,
    DATE_ADD(CAST(src.start_datetime AS DATE), INTERVAL ds.offset_days DAY) AS measurement_date,
    DATETIME_ADD(src.start_datetime, INTERVAL ds.offset_days DAY) AS measurement_datetime,
    CAST(NULL AS STRING)                    AS measurement_time,
    src.type_concept_id                     AS measurement_type_concept_id,
    src.operator_concept_id                 AS operator_concept_id,
    src.value_as_number                     AS value_as_number,
    CAST(NULL AS INT64)                     AS value_as_concept_id,
    CAST(NULL AS INT64)                     AS unit_concept_id,
    CAST(NULL AS INT64)                     AS range_low,
    CAST(NULL AS INT64)                     AS range_high,
    CAST(NULL AS INT64)                     AS provider_id,
    vis.visit_occurrence_id                 AS visit_occurrence_id,
    CAST(NULL AS INT64)                     AS visit_detail_id,
    src.source_code                         AS measurement_source_value,
    src.source_concept_id                   AS measurement_source_concept_id,
    CAST(NULL AS STRING)                    AS unit_source_value,
    src.value_source_value                  AS value_source_value,
    organism.observation_id                 AS measurement_event_id,
    IF(organism.observation_id IS NOT NULL, src.meas_event_field_concept_id, NULL) AS meas_event_field_concept_id,
    CONCAT('measurement.', src.unit_id)     AS unit_id,
    src.load_table_id                       AS load_table_id,
    src.load_row_id                         AS load_row_id,
    src.trace_id                            AS trace_id
FROM
    @etl_project.@etl_dataset.lk_microbiology_measurement_ast src
INNER JOIN
    @etl_project.@etl_dataset.person per
        ON CAST(src.subject_id AS STRING) = per.person_source_value
LEFT JOIN
    @etl_project.@etl_dataset.observation organism
        ON organism.observation_id = src.organism_measurement_id
        AND organism.person_id = per.person_id
        AND organism.unit_id = 'observation.micro.organism'
INNER JOIN
    @etl_project.@etl_dataset.lk_visit_clean visit_lookup
        ON visit_lookup.hadm_id = src.hadm_id
INNER JOIN
    @etl_project.@etl_dataset.visit_occurrence vis
        ON vis.visit_occurrence_id = visit_lookup.visit_occurrence_id
LEFT JOIN
    @etl_project.@etl_dataset.person_date_shift_lookup ds
        ON per.person_id = ds.person_id
;

-- -------------------------------------------------------------------
-- measurement
-- Rule 10 (waveform)
-- wf demo poc: 1,500 rows from 1,500 rows in mapped
-- -------------------------------------------------------------------

-- -------------------------------------------------------------------
-- Rule 4
-- Outputevents
-- -------------------------------------------------------------------

INSERT INTO `@etl_project`.@etl_dataset.measurement
SELECT
    src.measurement_id                      AS measurement_id,
    per.person_id                           AS person_id,
    COALESCE(src.target_concept_id, 0)      AS measurement_concept_id,
    DATE_ADD(CAST(src.start_datetime AS DATE), INTERVAL ds.offset_days DAY) AS measurement_date,
    DATETIME_ADD(src.start_datetime, INTERVAL ds.offset_days DAY) AS measurement_datetime,
    CAST(NULL AS STRING)                    AS measurement_time,
    src.type_concept_id                     AS measurement_type_concept_id,
    CAST(NULL AS INT64)                     AS operator_concept_id,
    src.value_as_number                     AS value_as_number,
    COALESCE(src.value_as_concept_id, 0)    AS value_as_concept_id,
    CAST(NULL AS INT64)                     AS unit_concept_id,
    CAST(NULL AS INT64)                     AS range_low,
    CAST(NULL AS INT64)                     AS range_high,
    CAST(NULL AS INT64)                     AS provider_id,
    vis.visit_occurrence_id                 AS visit_occurrence_id,
    CAST(NULL AS INT64)                     AS visit_detail_id,
    src.source_code                         AS measurement_source_value,
    src.source_concept_id                   AS measurement_source_concept_id,
    src.unit_source_value                   AS unit_source_value,
    src.value_source_value                  AS value_source_value,
    CAST(NULL AS INT64)                     AS measurement_event_id,
    CAST(NULL AS INT64)                     AS meas_event_field_concept_id,
    --
    CONCAT('measurement.', src.unit_id)     AS unit_id,
    src.load_table_id               AS load_table_id,
    src.load_row_id                 AS load_row_id,
    src.trace_id                    AS trace_id
FROM
    `@etl_project`.@etl_dataset.lk_outputevents_mapped src
INNER JOIN
    `@etl_project`.@etl_dataset.person per
        ON CAST(src.subject_id AS STRING) = per.person_source_value
INNER JOIN
    @etl_project.@etl_dataset.lk_visit_clean visit_lookup
        ON visit_lookup.hadm_id = src.hadm_id
INNER JOIN
    @etl_project.@etl_dataset.visit_occurrence vis
        ON vis.visit_occurrence_id = visit_lookup.visit_occurrence_id
LEFT JOIN
    @etl_project.@etl_dataset.person_date_shift_lookup ds
        ON per.person_id = ds.person_id
WHERE
    COALESCE(src.target_domain_id, 'Measurement') = 'Measurement'
;

-- -------------------------------------------------------------------
-- Rule 5
-- Inputevents
-- -------------------------------------------------------------------

INSERT INTO `@etl_project`.@etl_dataset.measurement
WITH inputevents_visit_detail_match AS (
    SELECT
        src.trace_id                            AS trace_id,
        vd.visit_detail_id                      AS visit_detail_id,
        ROW_NUMBER() OVER (
            PARTITION BY src.trace_id
            ORDER BY vd.visit_detail_start_datetime, vd.visit_detail_id
        )                                       AS row_num,
        COUNT(*) OVER (
            PARTITION BY src.trace_id
        )                                       AS match_count
    FROM
        `@etl_project`.@etl_dataset.lk_inputevents_mapped src
    INNER JOIN
        `@etl_project`.@etl_dataset.person per
            ON CAST(src.subject_id AS STRING) = per.person_source_value
    INNER JOIN
        `@etl_project`.@etl_dataset.lk_visit_clean visit_lookup
            ON visit_lookup.hadm_id = src.hadm_id
    INNER JOIN
        `@etl_project`.@etl_dataset.visit_occurrence vis
            ON vis.visit_occurrence_id = visit_lookup.visit_occurrence_id
    LEFT JOIN
        `@etl_project`.@etl_dataset.person_date_shift_lookup ds
            ON per.person_id = ds.person_id
    INNER JOIN
        `@etl_project`.@etl_dataset.visit_detail vd
            ON vd.person_id = per.person_id
            AND vd.visit_occurrence_id = vis.visit_occurrence_id
            AND DATETIME_ADD(src.start_datetime, INTERVAL ds.offset_days DAY) >= vd.visit_detail_start_datetime
            AND (DATETIME_ADD(src.start_datetime, INTERVAL ds.offset_days DAY) < vd.visit_detail_end_datetime
                OR (COALESCE(vd.unit_id, '') != 'visit_detail.transfers'
                    AND DATETIME_ADD(src.start_datetime, INTERVAL ds.offset_days DAY) = vd.visit_detail_end_datetime))
    WHERE
        src.target_domain_id = 'Measurement'
)
SELECT
    src.inputevent_id                        AS measurement_id,
    per.person_id                            AS person_id,
    COALESCE(src.target_concept_id, 0)       AS measurement_concept_id,
    DATE_ADD(CAST(src.start_datetime AS DATE), INTERVAL ds.offset_days DAY) AS measurement_date,
    DATETIME_ADD(src.start_datetime, INTERVAL ds.offset_days DAY) AS measurement_datetime,
    CAST(NULL AS STRING)                     AS measurement_time,
    src.type_concept_id                      AS measurement_type_concept_id,
    CAST(NULL AS INT64)                      AS operator_concept_id,
    src.quantity                             AS value_as_number,
    CAST(NULL AS INT64)                      AS value_as_concept_id,
    src.unit_concept_id                      AS unit_concept_id,
    CAST(NULL AS INT64)                      AS range_low,
    CAST(NULL AS INT64)                      AS range_high,
    CAST(NULL AS INT64)                      AS provider_id,
    vis.visit_occurrence_id                  AS visit_occurrence_id,
    vdm.visit_detail_id                      AS visit_detail_id,
    src.source_code                          AS measurement_source_value,
    src.source_concept_id                    AS measurement_source_concept_id,
    src.quantity_source_value                AS unit_source_value,
    CAST(src.rate AS STRING)                 AS value_source_value,
    CAST(NULL AS INT64)                      AS measurement_event_id,
    CAST(NULL AS INT64)                      AS meas_event_field_concept_id,
    --
    CONCAT('measurement.', src.unit_id)      AS unit_id,
    src.load_table_id                        AS load_table_id,
    src.load_row_id                          AS load_row_id,
    src.trace_id                             AS trace_id
FROM
    `@etl_project`.@etl_dataset.lk_inputevents_mapped src
INNER JOIN
    `@etl_project`.@etl_dataset.person per
        ON CAST(src.subject_id AS STRING) = per.person_source_value
INNER JOIN
    `@etl_project`.@etl_dataset.lk_visit_clean visit_lookup
        ON visit_lookup.hadm_id = src.hadm_id
INNER JOIN
    `@etl_project`.@etl_dataset.visit_occurrence vis
        ON vis.visit_occurrence_id = visit_lookup.visit_occurrence_id
LEFT JOIN (
    SELECT
        trace_id,
        visit_detail_id
    FROM inputevents_visit_detail_match
    WHERE row_num = 1
      AND match_count = 1
) vdm
    ON src.trace_id = vdm.trace_id
LEFT JOIN
    `@etl_project`.@etl_dataset.person_date_shift_lookup ds
        ON per.person_id = ds.person_id
WHERE
    src.target_domain_id = 'Measurement'
;
