-- bq:multi-statement
-- -------------------------------------------------------------------
-- @2020, Odysseus Data Services, Inc. All rights reserved
-- MIMIC IV CDM Conversion
-- -------------------------------------------------------------------
-- -------------------------------------------------------------------
-- Populate procedure_occurrence table
-- 
-- Dependencies: run after 
--      person.sql,
--      visit_occurrence,
--      lk_procedure_occurrence
--      lk_meas_specimen
-- -------------------------------------------------------------------

-- -------------------------------------------------------------------
-- Known issues / Open points:
--
-- TRUNCATE TABLE is not supported, organize create or replace
--
-- -------------------------------------------------------------------


-- -------------------------------------------------------------------
-- procedure_occurrence
-- -------------------------------------------------------------------

--HINT DISTRIBUTE_ON_KEY(person_id)
CREATE TEMP TABLE `_SESSION.procedure_occurrence_staged`
(
    procedure_occurrence_id     INT64     not null ,
    person_id                   INT64     not null ,
    procedure_concept_id        INT64     not null ,
    procedure_date              DATE      not null ,
    procedure_datetime          DATETIME           ,
    procedure_end_date          DATE               ,
    procedure_end_datetime      DATETIME           ,
    procedure_type_concept_id   INT64     not null ,
    modifier_concept_id         INT64              ,
    quantity                    INT64              ,
    provider_id                 INT64              ,
    visit_occurrence_id         INT64              ,
    visit_detail_id             INT64              ,
    procedure_source_value      STRING             ,
    procedure_source_concept_id INT64              ,
    modifier_source_value      STRING              ,
    -- 
    unit_id                       STRING,
    load_table_id                 STRING,
    load_row_id                   INT64,
    trace_id                      STRING
)
;

-- -------------------------------------------------------------------
-- Rules 1-4
-- lk_procedure_mapped
-- -------------------------------------------------------------------

INSERT INTO `_SESSION.procedure_occurrence_staged`
SELECT
    0                                           AS procedure_occurrence_id,
    per.person_id                               AS person_id,
    src.target_concept_id                       AS procedure_concept_id,
    DATE_ADD(CAST(src.start_datetime AS DATE), INTERVAL ds.offset_days DAY) AS procedure_date,
    DATETIME_ADD(src.start_datetime, INTERVAL ds.offset_days DAY) AS procedure_datetime,
    CAST(NULL AS DATE)                          AS procedure_end_date,
    CAST(NULL AS DATETIME)                      AS procedure_end_datetime,
    src.type_concept_id                         AS procedure_type_concept_id,
    0                                           AS modifier_concept_id,
    CAST(src.quantity AS INT64)                 AS quantity,
    CAST(NULL AS INT64)                         AS provider_id,
    vis.visit_occurrence_id                     AS visit_occurrence_id,
    CAST(NULL AS INT64)                         AS visit_detail_id,
    src.source_code                             AS procedure_source_value,
    src.source_concept_id                       AS procedure_source_concept_id,
    CAST(NULL AS STRING)                        AS modifier_source_value,
    -- 
    CONCAT('procedure.', src.unit_id)           AS unit_id,
    src.load_table_id               AS load_table_id,
    src.load_row_id                 AS load_row_id,
    src.trace_id                    AS trace_id
FROM
    @etl_project.@etl_dataset.lk_procedure_mapped src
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
    src.target_domain_id = 'Procedure'
;

-- -------------------------------------------------------------------
-- Rule 5
-- lk_observation_mapped, possible DRG codes
-- -------------------------------------------------------------------

INSERT INTO `_SESSION.procedure_occurrence_staged`
SELECT
    0                                           AS procedure_occurrence_id,
    per.person_id                               AS person_id,
    src.target_concept_id                       AS procedure_concept_id,
    DATE_ADD(CAST(src.start_datetime AS DATE), INTERVAL ds.offset_days DAY) AS procedure_date,
    DATETIME_ADD(src.start_datetime, INTERVAL ds.offset_days DAY) AS procedure_datetime,
    CAST(NULL AS DATE)                          AS procedure_end_date,
    CAST(NULL AS DATETIME)                      AS procedure_end_datetime,
    src.type_concept_id                         AS procedure_type_concept_id,
    0                                           AS modifier_concept_id,
    CAST(NULL AS INT64)                         AS quantity,
    CAST(NULL AS INT64)                         AS provider_id,
    vis.visit_occurrence_id                     AS visit_occurrence_id,
    CAST(NULL AS INT64)                         AS visit_detail_id,
    src.source_code                             AS procedure_source_value,
    src.source_concept_id                       AS procedure_source_concept_id,
    CAST(NULL AS STRING)                        AS modifier_source_value,
    -- 
    CONCAT('procedure.', src.unit_id)           AS unit_id,
    src.load_table_id               AS load_table_id,
    src.load_row_id                 AS load_row_id,
    src.trace_id                    AS trace_id
FROM
    @etl_project.@etl_dataset.lk_observation_mapped src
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
    src.target_domain_id = 'Procedure'
;

-- -------------------------------------------------------------------
-- Rule 6
-- lk_specimen_mapped, small part of specimen is mapped to Procedure
-- -------------------------------------------------------------------

INSERT INTO `_SESSION.procedure_occurrence_staged`
SELECT
    0                                           AS procedure_occurrence_id,
    per.person_id                               AS person_id,
    src.target_concept_id                       AS procedure_concept_id,
    DATE_ADD(CAST(src.start_datetime AS DATE), INTERVAL ds.offset_days DAY) AS procedure_date,
    DATETIME_ADD(src.start_datetime, INTERVAL ds.offset_days DAY) AS procedure_datetime,
    CAST(NULL AS DATE)                          AS procedure_end_date,
    CAST(NULL AS DATETIME)                      AS procedure_end_datetime,
    src.type_concept_id                         AS procedure_type_concept_id,
    0                                           AS modifier_concept_id,
    CAST(NULL AS INT64)                         AS quantity,
    CAST(NULL AS INT64)                         AS provider_id,
    vis.visit_occurrence_id                     AS visit_occurrence_id,
    CAST(NULL AS INT64)                         AS visit_detail_id,
    src.source_code                             AS procedure_source_value,
    src.source_concept_id                       AS procedure_source_concept_id,
    CAST(NULL AS STRING)                        AS modifier_source_value,
    -- 
    CONCAT('procedure.', src.unit_id)           AS unit_id,
    src.load_table_id                           AS load_table_id,
    src.load_row_id                             AS load_row_id,
    src.trace_id                                AS trace_id
FROM
    @etl_project.@etl_dataset.lk_specimen_mapped src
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
    src.target_domain_id = 'Procedure'
;


-- -------------------------------------------------------------------
-- Rule 7
-- lk_chartevents_mapped, a part of chartevents table is mapped to Procedure
-- -------------------------------------------------------------------

INSERT INTO `_SESSION.procedure_occurrence_staged`
SELECT
    0                                                           AS procedure_occurrence_id,
    per.person_id                                               AS person_id,
    src.target_concept_id                                       AS procedure_concept_id,
    DATE_ADD(CAST(src.start_datetime AS DATE), INTERVAL ds.offset_days DAY) AS procedure_date,
    DATETIME_ADD(src.start_datetime, INTERVAL ds.offset_days DAY) AS procedure_datetime,
    CAST(NULL AS DATE)                                          AS procedure_end_date,
    CAST(NULL AS DATETIME)                                      AS procedure_end_datetime,
    src.type_concept_id                                         AS procedure_type_concept_id,
    0                                                           AS modifier_concept_id,
    CAST(NULL AS INT64)                                         AS quantity,
    CAST(NULL AS INT64)                                         AS provider_id,
    vis.visit_occurrence_id                                     AS visit_occurrence_id,
    CAST(NULL AS INT64)                                         AS visit_detail_id,
    src.source_code                                             AS procedure_source_value,
    src.source_concept_id                                       AS procedure_source_concept_id,
    CAST(NULL AS STRING)                                        AS modifier_source_value,
    -- 
    CONCAT('procedure.', src.unit_id)                           AS unit_id,
    src.load_table_id                                           AS load_table_id,
    src.load_row_id                                             AS load_row_id,
    src.trace_id                                                AS trace_id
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
    src.target_domain_id = 'Procedure'
;


-- -------------------------------------------------------------------
-- Rule 8
-- inputevents
-- -------------------------------------------------------------------

INSERT INTO `_SESSION.procedure_occurrence_staged`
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
        @etl_project.@etl_dataset.lk_inputevents_mapped src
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
    INNER JOIN
        @etl_project.@etl_dataset.visit_detail vd
            ON vd.person_id = per.person_id
            AND vd.visit_occurrence_id = vis.visit_occurrence_id
            AND DATETIME_ADD(src.start_datetime, INTERVAL ds.offset_days DAY) >= vd.visit_detail_start_datetime
            AND (DATETIME_ADD(src.start_datetime, INTERVAL ds.offset_days DAY) < vd.visit_detail_end_datetime
                OR (COALESCE(vd.unit_id, '') != 'visit_detail.transfers'
                    AND DATETIME_ADD(src.start_datetime, INTERVAL ds.offset_days DAY) = vd.visit_detail_end_datetime))
    WHERE
        src.target_domain_id = 'Procedure'
)
SELECT
    0                                           AS procedure_occurrence_id,
    per.person_id                               AS person_id,
    src.target_concept_id                       AS procedure_concept_id,
    DATE_ADD(CAST(src.start_datetime AS DATE), INTERVAL ds.offset_days DAY) AS procedure_date,
    DATETIME_ADD(src.start_datetime, INTERVAL ds.offset_days DAY) AS procedure_datetime,
    DATE_ADD(CAST(src.end_datetime AS DATE), INTERVAL ds.offset_days DAY) AS procedure_end_date,
    DATETIME_ADD(src.end_datetime, INTERVAL ds.offset_days DAY) AS procedure_end_datetime,
    src.type_concept_id                         AS procedure_type_concept_id,
    0                                           AS modifier_concept_id,
    CAST(
        IF(ROUND(src.quantity) = src.quantity, src.quantity, NULL)
        AS INT64)                               AS quantity,
    CAST(NULL AS INT64)                         AS provider_id,
    vis.visit_occurrence_id                     AS visit_occurrence_id,
    vdm.visit_detail_id                         AS visit_detail_id,
    src.source_code                             AS procedure_source_value,
    src.source_concept_id                       AS procedure_source_concept_id,
    CAST(NULL AS STRING)                        AS modifier_source_value,
    -- 
    CONCAT('procedure.', src.unit_id)           AS unit_id,
    src.load_table_id                           AS load_table_id,
    src.load_row_id                             AS load_row_id,
    src.trace_id                                AS trace_id
FROM
    @etl_project.@etl_dataset.lk_inputevents_mapped src
INNER JOIN
    @etl_project.@etl_dataset.person per
        ON CAST(src.subject_id AS STRING) = per.person_source_value
INNER JOIN
    @etl_project.@etl_dataset.lk_visit_clean visit_lookup
        ON visit_lookup.hadm_id = src.hadm_id
INNER JOIN
    @etl_project.@etl_dataset.visit_occurrence vis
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
    @etl_project.@etl_dataset.person_date_shift_lookup ds
        ON per.person_id = ds.person_id
WHERE
    src.target_domain_id = 'Procedure'
;

-- Number identical source keys without discarding rows. Copies with the same
-- key have a stable set of IDs, but cannot be individually tracked across staging.
CREATE TEMP TABLE `_SESSION.procedure_occurrence_keyed` AS
    SELECT
        o.*,
        TO_JSON_STRING((SELECT AS STRUCT o.* EXCEPT(procedure_occurrence_id, load_row_id))) AS output_key,
        CASE o.load_table_id
            WHEN 'chartevents' THEN ce.load_row_id IS NOT NULL
            WHEN 'datetimeevents' THEN dt.load_row_id IS NOT NULL
            WHEN 'procedureevents' THEN pe.load_row_id IS NOT NULL
            WHEN 'procedures_icd' THEN icd.load_row_id IS NOT NULL
            WHEN 'inputevents' THEN ie.load_row_id IS NOT NULL
            ELSE TRUE
        END AS source_found,
        TO_JSON_STRING(STRUCT(
            o.unit_id AS source,
            o.load_table_id AS source_table,
            o.procedure_concept_id AS target_concept,
            o.procedure_source_value AS source_value,
            o.procedure_source_concept_id AS source_concept,
            o.procedure_type_concept_id AS type_concept,
            o.trace_id AS trace,
            CASE o.load_table_id
                WHEN 'chartevents' THEN TO_JSON_STRING(STRUCT(
                    ce.subject_id, ce.hadm_id, ce.stay_id, ce.itemid,
                    ce.charttime, ce.value, ce.valuenum, ce.valueuom))
                WHEN 'datetimeevents' THEN TO_JSON_STRING(STRUCT(
                    dt.subject_id, dt.hadm_id, dt.stay_id, dt.itemid,
                    dt.charttime, dt.value))
                WHEN 'procedureevents' THEN TO_JSON_STRING(STRUCT(
                    pe.subject_id, pe.hadm_id, pe.stay_id, pe.itemid,
                    pe.starttime, pe.value, pe.orderid))
                WHEN 'procedures_icd' THEN TO_JSON_STRING(STRUCT(
                    icd.subject_id, icd.hadm_id, icd.seq_num, icd.icd_code, icd.icd_version))
                WHEN 'inputevents' THEN TO_JSON_STRING(STRUCT(
                    ie.subject_id, ie.hadm_id, ie.stay_id, ie.starttime, ie.endtime,
                    ie.storetime, ie.itemid, ie.amount, ie.amountuom, ie.rate, ie.rateuom,
                    ie.ordercategoryname, ie.ordercategorydescription, ie.statusdescription,
                    ie.patientweight, ie.totalamount, ie.totalamountuom))
                ELSE NULL
            END AS source_fields
        )) AS identity_key
    FROM `_SESSION.procedure_occurrence_staged` o
    LEFT JOIN @etl_project.@etl_dataset.src_chartevents ce
        ON o.load_table_id = 'chartevents' AND o.load_row_id = ce.load_row_id
    LEFT JOIN @etl_project.@etl_dataset.src_datetimeevents dt
        ON o.load_table_id = 'datetimeevents' AND o.load_row_id = dt.load_row_id
    LEFT JOIN @etl_project.@etl_dataset.src_procedureevents pe
        ON o.load_table_id = 'procedureevents' AND o.load_row_id = pe.load_row_id
    LEFT JOIN @etl_project.@etl_dataset.src_procedures_icd icd
        ON o.load_table_id = 'procedures_icd' AND o.load_row_id = icd.load_row_id
    LEFT JOIN @etl_project.@etl_dataset.src_inputevents ie
        ON o.load_table_id = 'inputevents' AND o.load_row_id = ie.load_row_id
;

ASSERT (
    SELECT COUNTIF(NOT source_found) = 0
    FROM `_SESSION.procedure_occurrence_keyed`
) AS 'procedure source rows must match staging';

ASSERT NOT EXISTS (
    SELECT output_key
    FROM (
        SELECT TO_JSON_STRING((SELECT AS STRUCT o.* EXCEPT(procedure_occurrence_id, load_row_id))) AS output_key,
            COUNT(*) AS row_count
        FROM `_SESSION.procedure_occurrence_staged` o
        GROUP BY output_key
    ) expected
    FULL OUTER JOIN (
        SELECT output_key, COUNT(*) AS row_count
        FROM `_SESSION.procedure_occurrence_keyed`
        GROUP BY output_key
    ) actual USING (output_key)
    WHERE expected.row_count IS DISTINCT FROM actual.row_count
) AS 'procedure source joins must not multiply rows';

CREATE TEMP TABLE `_SESSION.procedure_occurrence_identified` AS
WITH numbered AS (
    SELECT *, ROW_NUMBER() OVER (
        PARTITION BY identity_key
        ORDER BY TO_JSON_STRING(STRUCT(
            person_id, procedure_date, procedure_datetime, procedure_end_date,
            procedure_end_datetime, modifier_concept_id, quantity, provider_id,
            visit_occurrence_id, visit_detail_id, modifier_source_value)), load_row_id
    ) AS occurrence_number
    FROM `_SESSION.procedure_occurrence_keyed`
)
SELECT
    * EXCEPT(output_key, source_found, identity_key, occurrence_number)
    REPLACE (`@etl_project.@etl_dataset`.obf_id_str(
        TO_JSON_STRING(STRUCT('procedure_occurrence' AS namespace, identity_key, occurrence_number)), 64
    ) AS procedure_occurrence_id)
FROM numbered
;

-- Refuse to publish a table with colliding IDs.
ASSERT (
    SELECT COUNT(*) = COUNT(DISTINCT procedure_occurrence_id)
    FROM `_SESSION.procedure_occurrence_identified`
) AS 'procedure_occurrence_id values must be unique';

CREATE OR REPLACE TABLE @etl_project.@etl_dataset.procedure_occurrence
(
    procedure_occurrence_id     INT64 NOT NULL,
    person_id                   INT64 NOT NULL,
    procedure_concept_id        INT64 NOT NULL,
    procedure_date              DATE NOT NULL,
    procedure_datetime          DATETIME,
    procedure_end_date          DATE,
    procedure_end_datetime      DATETIME,
    procedure_type_concept_id   INT64 NOT NULL,
    modifier_concept_id         INT64,
    quantity                    INT64,
    provider_id                 INT64,
    visit_occurrence_id         INT64,
    visit_detail_id             INT64,
    procedure_source_value      STRING,
    procedure_source_concept_id INT64,
    modifier_source_value       STRING,
    unit_id                     STRING,
    load_table_id               STRING,
    load_row_id                 INT64,
    trace_id                    STRING
)
AS SELECT * FROM `_SESSION.procedure_occurrence_identified`
;

