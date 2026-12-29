CREATE TEMP TABLE `_SESSION.procedure_occurrence_staged` (
    procedure_occurrence_id INT64, person_id INT64, procedure_concept_id INT64,
    procedure_date DATE, procedure_datetime DATETIME, procedure_end_date DATE,
    procedure_end_datetime DATETIME, procedure_type_concept_id INT64,
    modifier_concept_id INT64, quantity INT64, provider_id INT64,
    visit_occurrence_id INT64, visit_detail_id INT64, procedure_source_value STRING,
    procedure_source_concept_id INT64, modifier_source_value STRING, unit_id STRING,
    load_table_id STRING, load_row_id INT64, trace_id STRING
);
INSERT INTO `_SESSION.procedure_occurrence_staged`
SELECT 0, 1, 42, DATE '2020-01-01', DATETIME '2020-01-01 00:00:00', NULL, NULL,
       1, 0, 1, NULL, 10, NULL, 'code', 2, NULL, unit_id, load_table_id, load_row_id, trace_id
FROM UNNEST([
    STRUCT('procedure.meas.chartevents' AS unit_id, 'chartevents' AS load_table_id, 1 AS load_row_id, 'shared' AS trace_id),
    ('procedure.meas.chartevents', 'chartevents', 2, 'shared'),
    ('procedure.meas.chartevents', 'chartevents', 3, 'shared'),
    ('procedure.meas.chartevents', 'chartevents', 4, 'shared'),
    ('procedure.proc.procedureevents', 'procedureevents', 5, 'shared'),
    ('procedure.proc.procedureevents', 'procedureevents', 6, 'shared'),
    ('procedure.proc.datetimeevents', 'datetimeevents', 7, 'shared'),
    ('procedure.drug.inputevents', 'inputevents', 8, 'shared'),
    ('procedure.proc.procedures_icd', 'procedures_icd', 9, 'shared'),
    ('procedure.proc.procedures_icd', 'procedures_icd', 10, 'shared'),
    ('procedure.micro.specimen', 'microbiologyevents', 11, 'shared'),
    ('procedure.drgcodes.description', 'drgcodes', 12, 'shared')
]);
CREATE TEMP TABLE `_SESSION.src_chartevents` AS
SELECT 1 AS subject_id, 10 AS hadm_id, 100 AS stay_id, 101 AS itemid,
       DATETIME '2020-01-01 00:00:00' AS charttime, 'a' AS value, 1.0 AS valuenum, 'mL' AS valueuom, id AS load_row_id
FROM UNNEST([1, 3, 4]) id
UNION ALL
SELECT 1, 10, 100, 102, DATETIME '2020-01-01 00:00:00', 'b', 1.0, 'mL', 2;
CREATE TEMP TABLE `_SESSION.src_datetimeevents` AS
SELECT 1 AS subject_id, 10 AS hadm_id, 100 AS stay_id, 101 AS itemid,
       DATETIME '2020-01-01 00:00:00' AS charttime, DATETIME '2019-12-30 00:00:00' AS value, 7 AS load_row_id;
CREATE TEMP TABLE `_SESSION.src_procedureevents` AS
SELECT 1 AS subject_id, 10 AS hadm_id, 100 AS stay_id, 101 AS itemid,
       DATETIME '2020-01-01 00:00:00' AS starttime, 1.0 AS value, id + 10 AS orderid, id AS load_row_id
FROM UNNEST([5, 6]) id;
CREATE TEMP TABLE `_SESSION.src_procedures_icd` AS
SELECT 1 AS subject_id, 10 AS hadm_id, id AS seq_num, 'code' AS icd_code, 10 AS icd_version,
       id + 8 AS load_row_id FROM UNNEST([1, 2]) id;
CREATE TEMP TABLE `_SESSION.src_inputevents` AS
SELECT 1 AS subject_id, 10 AS hadm_id, 100 AS stay_id,
       DATETIME '2020-01-01 00:00:00' AS starttime, DATETIME '2020-01-01 01:00:00' AS endtime,
       DATETIME '2020-01-01 00:01:00' AS storetime, 101 AS itemid, 1.0 AS amount,
       'mL' AS amountuom, 1.0 AS rate, 'mL/h' AS rateuom, 'cat' AS ordercategoryname,
       'desc' AS ordercategorydescription, 'finished' AS statusdescription, 70.0 AS patientweight,
       1.0 AS totalamount, 'mL' AS totalamountuom, 8 AS load_row_id;
