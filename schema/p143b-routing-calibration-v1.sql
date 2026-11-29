CREATE TABLE IF NOT EXISTS p143b_engineering_prior (
    rule_id TEXT NOT NULL,
    revision INTEGER NOT NULL,
    dimension TEXT NOT NULL CHECK (dimension IN ('complexity','external_need')),
    alpha REAL NOT NULL CHECK (alpha > 0),
    beta REAL NOT NULL CHECK (beta > 0),
    provenance TEXT NOT NULL,
    PRIMARY KEY (rule_id, revision, dimension),
    FOREIGN KEY (rule_id, revision) REFERENCES p143_rule(rule_id, revision)
);

CREATE TABLE IF NOT EXISTS p143b_independent_label (
    corpus_sha256 TEXT NOT NULL,
    case_id TEXT NOT NULL,
    dimension TEXT NOT NULL CHECK (dimension IN ('complexity','external_need')),
    evidence_group TEXT NOT NULL,
    rule_id TEXT NOT NULL,
    revision INTEGER NOT NULL,
    expected TEXT NOT NULL CHECK (expected IN ('A','B','C')),
    predicted TEXT NOT NULL CHECK (predicted IN ('A','B','C')),
    provenance TEXT NOT NULL CHECK (length(provenance) > 0),
    PRIMARY KEY (corpus_sha256, case_id, dimension, evidence_group),
    FOREIGN KEY (rule_id, revision, dimension) REFERENCES p143b_engineering_prior(rule_id, revision, dimension)
);

CREATE VIEW IF NOT EXISTS p143b_evidence_count AS
SELECT rule_id, revision, dimension, count(*) AS evaluated,
       sum(expected = predicted) AS correct
FROM p143b_independent_label GROUP BY rule_id, revision, dimension;

CREATE VIEW IF NOT EXISTS p143b_posterior AS
WITH parameters AS (
    SELECT p.rule_id, p.revision, p.dimension,
           coalesce(c.evaluated, 0) AS evaluated, coalesce(c.correct, 0) AS correct,
           p.alpha + coalesce(c.correct, 0) AS alpha,
           p.beta + coalesce(c.evaluated - c.correct, 0) AS beta
    FROM p143b_engineering_prior p LEFT JOIN p143b_evidence_count c
    USING (rule_id, revision, dimension)
)
SELECT *, alpha / (alpha + beta) AS mean,
       (alpha * beta) / ((alpha + beta) * (alpha + beta) * (alpha + beta + 1)) AS variance
FROM parameters;

CREATE TABLE IF NOT EXISTS p143b_session_snapshot (
    session_id TEXT PRIMARY KEY,
    recorded_utc TEXT NOT NULL,
    snapshot_json TEXT NOT NULL
);
