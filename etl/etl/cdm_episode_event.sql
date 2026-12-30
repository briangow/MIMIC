-- -------------------------------------------------------------------
-- @2026, Odysseus Data Services, Inc. All rights reserved
-- MIMIC IV CDM Conversion
-- -------------------------------------------------------------------
-- -------------------------------------------------------------------
-- Populate episode_event table for microbiology SOP-aligned parallel build
--
-- Dependencies: run after
--      cdm_episode.sql
--      cdm_specimen.sql
--      cdm_measurement.sql
--      cdm_observation.sql
-- -------------------------------------------------------------------

CREATE OR REPLACE TABLE @etl_project.@etl_dataset.episode_event
(
  episode_id                     INT64     not null ,
  event_id                       INT64     not null ,
  episode_event_field_concept_id INT64     not null,
  --
  unit_id                        STRING
)
;

-- Parent specimen episode -> specimen
INSERT INTO @etl_project.@etl_dataset.episode_event
SELECT
    src.episode_id                               AS episode_id,
    src.specimen_id                              AS event_id,
    1147049                                      AS episode_event_field_concept_id, -- specimen.specimen_id
    'episode_event.micro.specimen'               AS unit_id
FROM
    @etl_project.@etl_dataset.lk_microbiology_episode_specimen src
WHERE EXISTS (
    SELECT 1
    FROM @etl_project.@etl_dataset.episode ep
    INNER JOIN @etl_project.@etl_dataset.specimen target
        ON target.specimen_id = src.specimen_id AND target.person_id = ep.person_id
    WHERE ep.episode_id = src.episode_id
)
;

-- Analysis episode -> organism observation
INSERT INTO @etl_project.@etl_dataset.episode_event
SELECT
    src.episode_id                               AS episode_id,
    src.observation_id                           AS event_id,
    1147165                                      AS episode_event_field_concept_id, -- observation.observation_id
    'episode_event.micro.organism_observation'   AS unit_id
FROM
    @etl_project.@etl_dataset.lk_microbiology_observation_organism src
WHERE EXISTS (
    SELECT 1
    FROM @etl_project.@etl_dataset.episode ep
    INNER JOIN @etl_project.@etl_dataset.observation target
        ON target.observation_id = src.observation_id AND target.person_id = ep.person_id
    WHERE ep.episode_id = src.episode_id
)
;

-- Analysis episode -> AST observation
INSERT INTO @etl_project.@etl_dataset.episode_event
SELECT
    src.episode_id                               AS episode_id,
    src.observation_id                           AS event_id,
    1147165                                      AS episode_event_field_concept_id, -- observation.observation_id
    'episode_event.micro.ast_observation'        AS unit_id
FROM
    @etl_project.@etl_dataset.lk_microbiology_observation_ast src
WHERE EXISTS (
    SELECT 1
    FROM @etl_project.@etl_dataset.episode ep
    INNER JOIN @etl_project.@etl_dataset.observation target
        ON target.observation_id = src.observation_id AND target.person_id = ep.person_id
    WHERE ep.episode_id = src.episode_id
)
;

-- Analysis episode -> test measurement
INSERT INTO @etl_project.@etl_dataset.episode_event
SELECT
    src.episode_id,
    src.measurement_id AS event_id,
    1147138 AS episode_event_field_concept_id,
    'episode_event.micro.test_measurement' AS unit_id
FROM @etl_project.@etl_dataset.lk_microbiology_measurement_test src
WHERE EXISTS (
    SELECT 1
    FROM @etl_project.@etl_dataset.episode ep
    INNER JOIN @etl_project.@etl_dataset.measurement target
        ON target.measurement_id = src.measurement_id AND target.person_id = ep.person_id
    WHERE ep.episode_id = src.episode_id
)
;

-- Analysis episode -> AST MIC / dilution measurement
INSERT INTO @etl_project.@etl_dataset.episode_event
SELECT
    src.episode_id                               AS episode_id,
    src.measurement_id                           AS event_id,
    1147138                                      AS episode_event_field_concept_id, -- measurement.measurement_id
    'episode_event.micro.ast_measurement'        AS unit_id
FROM
    @etl_project.@etl_dataset.lk_microbiology_measurement_ast src
WHERE EXISTS (
    SELECT 1
    FROM @etl_project.@etl_dataset.episode ep
    INNER JOIN @etl_project.@etl_dataset.measurement target
        ON target.measurement_id = src.measurement_id AND target.person_id = ep.person_id
    WHERE ep.episode_id = src.episode_id
)
;