CREATE TABLE IF NOT EXISTS p143_rule (
    rule_id TEXT NOT NULL, revision INTEGER NOT NULL CHECK (revision > 0),
    language TEXT NOT NULL CHECK (language IN ('sk','en','both')),
    phase TEXT NOT NULL CHECK (phase IN ('PRE','POST')),
    polarity TEXT NOT NULL CHECK (polarity IN ('POSITIVE','NEGATIVE','CONTEXT')),
    pattern TEXT NOT NULL, match_type TEXT NOT NULL,
    complexity TEXT NOT NULL CHECK (complexity IN ('A','B','C','U')),
    external_need TEXT NOT NULL CHECK (external_need IN ('A','B','C','U')),
    complexity_prior REAL NOT NULL CHECK (complexity_prior BETWEEN 0 AND 1),
    external_need_prior REAL NOT NULL CHECK (external_need_prior BETWEEN 0 AND 1),
    semantic_reason TEXT NOT NULL, evidence_group TEXT NOT NULL, provenance TEXT NOT NULL,
    enabled INTEGER NOT NULL CHECK (enabled IN (0,1)),
    PRIMARY KEY (rule_id, revision)
);

CREATE TABLE IF NOT EXISTS p143_observation (
    session_id TEXT NOT NULL, case_id TEXT NOT NULL, recorded_utc TEXT NOT NULL,
    observation_json TEXT NOT NULL,
    PRIMARY KEY (session_id, case_id)
);

CREATE TABLE IF NOT EXISTS p143_calibration_label (
    evaluation_id TEXT NOT NULL, evidence_group TEXT NOT NULL,
    rule_id TEXT NOT NULL, revision INTEGER NOT NULL,
    dimension TEXT NOT NULL CHECK (dimension IN ('complexity','external_need')),
    expected TEXT NOT NULL CHECK (expected IN ('A','B','C')),
    predicted TEXT NOT NULL CHECK (predicted IN ('A','B','C')),
    label_provenance TEXT NOT NULL,
    PRIMARY KEY (evaluation_id, dimension, evidence_group),
    FOREIGN KEY (rule_id, revision) REFERENCES p143_rule(rule_id, revision)
);

CREATE VIEW IF NOT EXISTS p143_calibration AS
SELECT rule_id, revision, dimension, count(*) AS evaluated,
       sum(CASE WHEN expected = predicted THEN 1 ELSE 0 END) AS correct
FROM p143_calibration_label GROUP BY rule_id, revision, dimension;
