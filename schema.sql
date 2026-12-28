CREATE TABLE IF NOT EXISTS machines (
  id              TEXT PRIMARY KEY,
  name            TEXT NOT NULL DEFAULT '',
  token_hash      TEXT,
  created_at      INTEGER NOT NULL,
  updated_at      INTEGER,
  ssh_host        TEXT,
  ssh_port        INTEGER,
  ssh_user        TEXT,
  ipv4            TEXT,
  ipv6            TEXT,
  credential_ref  TEXT,
  region          TEXT,
  line            TEXT,
  purpose         TEXT,
  notes           TEXT,
  tags            TEXT,
  provider        TEXT,
  price           REAL,
  currency        TEXT,
  billing_cycle   TEXT,
  expires_at      TEXT,
  last_seen       INTEGER,
  info            TEXT,
  inventory       TEXT,
  inventory_at    INTEGER,
  offline_since   INTEGER,
  offline_alerted INTEGER NOT NULL DEFAULT 0,
  expiry_alerted  TEXT,
  no_agent        INTEGER NOT NULL DEFAULT 0,
  probe_id        TEXT
);
CREATE TABLE IF NOT EXISTS changelog (
  id       INTEGER PRIMARY KEY AUTOINCREMENT,
  ts       INTEGER NOT NULL,
  machine  TEXT,
  author   TEXT NOT NULL,
  summary  TEXT NOT NULL,
  reason   TEXT,
  details  TEXT
);
CREATE INDEX IF NOT EXISTS changelog_machine_ts ON changelog(machine, ts DESC);
CREATE TABLE IF NOT EXISTS audit (
  id        INTEGER PRIMARY KEY AUTOINCREMENT,
  ts        INTEGER NOT NULL,
  machine   TEXT,
  tool      TEXT NOT NULL,
  args      TEXT,
  decision  TEXT NOT NULL,
  ok        INTEGER,
  summary   TEXT,
  actor     TEXT
);
CREATE INDEX IF NOT EXISTS audit_machine_ts ON audit(machine, ts DESC);
CREATE TABLE IF NOT EXISTS config_versions (
  id       INTEGER PRIMARY KEY AUTOINCREMENT,
  ts       INTEGER NOT NULL,
  machine  TEXT NOT NULL,
  path     TEXT NOT NULL,
  actor    TEXT,
  tool     TEXT NOT NULL,
  diff     TEXT,
  sha256   TEXT,
  backup   TEXT
);
CREATE INDEX IF NOT EXISTS config_versions_machine_ts ON config_versions(machine, ts DESC);
CREATE TABLE IF NOT EXISTS incidents (
  id         INTEGER PRIMARY KEY AUTOINCREMENT,
  machine    TEXT,
  kind       TEXT NOT NULL,
  title      TEXT NOT NULL,
  opened_at  INTEGER NOT NULL,
  ended_at   INTEGER,
  symptom    TEXT,
  cause      TEXT,
  solution   TEXT,
  author     TEXT
);
CREATE INDEX IF NOT EXISTS incidents_machine_ts ON incidents(machine, opened_at DESC);
CREATE TABLE IF NOT EXISTS links (
  src         TEXT NOT NULL,
  dst         TEXT NOT NULL,
  port        INTEGER NOT NULL DEFAULT 0,
  label       TEXT,
  updated_at  INTEGER NOT NULL,
  PRIMARY KEY (src, dst, port)
);
CREATE TABLE IF NOT EXISTS route_samples (
  ts    INTEGER NOT NULL,
  src   TEXT NOT NULL,
  dst   TEXT NOT NULL,
  port  INTEGER NOT NULL,
  ok    INTEGER NOT NULL,
  ms    INTEGER
);
CREATE INDEX IF NOT EXISTS route_samples_link_ts ON route_samples(src, dst, port, ts DESC);
CREATE INDEX IF NOT EXISTS route_samples_ts ON route_samples(ts);
CREATE TABLE IF NOT EXISTS route_results (
  id      INTEGER PRIMARY KEY AUTOINCREMENT,
  ts      INTEGER NOT NULL,
  path    TEXT NOT NULL,
  port    INTEGER NOT NULL DEFAULT 0,
  works   INTEGER NOT NULL,
  mbps    REAL,
  ms      REAL,
  effect  TEXT,
  method  TEXT NOT NULL,
  note    TEXT,
  author  TEXT
);
CREATE INDEX IF NOT EXISTS route_results_path ON route_results(path, port, id DESC);
CREATE TABLE IF NOT EXISTS lessons (
  id            INTEGER PRIMARY KEY AUTOINCREMENT,
  ts            INTEGER NOT NULL,
  machine       TEXT,
  kind          TEXT NOT NULL,
  text          TEXT NOT NULL,
  author        TEXT NOT NULL,
  confirmed_at  INTEGER NOT NULL,
  retired_at    INTEGER,
  retired_why   TEXT
);
CREATE INDEX IF NOT EXISTS lessons_machine ON lessons(machine, retired_at);
CREATE TABLE IF NOT EXISTS lesson_seen (
  actor_id  TEXT NOT NULL,
  machine   TEXT NOT NULL,
  last_id   INTEGER NOT NULL,
  ts        INTEGER NOT NULL,
  PRIMARY KEY (actor_id, machine)
);
CREATE INDEX IF NOT EXISTS audit_ts ON audit(ts);
CREATE TABLE IF NOT EXISTS drift (
  machine      TEXT PRIMARY KEY,
  baseline     TEXT NOT NULL,
  baseline_at  INTEGER NOT NULL,
  seen         TEXT
);
CREATE TABLE IF NOT EXISTS auto_windows (
  scope     TEXT NOT NULL,
  actor_id  TEXT NOT NULL,
  until     INTEGER NOT NULL,
  PRIMARY KEY (scope, actor_id)
);
CREATE TABLE IF NOT EXISTS inflight (
  id        TEXT PRIMARY KEY,
  machine   TEXT NOT NULL,
  actor_id  TEXT,
  title     TEXT NOT NULL,
  status    TEXT NOT NULL,
  exp       INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS settings (
  key    TEXT PRIMARY KEY,
  value  TEXT,
  ts     INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS agents (
  id          TEXT PRIMARY KEY,
  name        TEXT NOT NULL,
  kind        TEXT NOT NULL,
  token_hash  TEXT UNIQUE,
  created_at  INTEGER NOT NULL,
  last_used   INTEGER,
  revoked_at  INTEGER
);
CREATE TABLE IF NOT EXISTS viewers (
  agent_id  TEXT PRIMARY KEY
);
CREATE TABLE IF NOT EXISTS installs (
  code_hash   TEXT PRIMARY KEY,
  machine     TEXT NOT NULL,
  expires_at  INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS login_codes (
  flow        TEXT PRIMARY KEY,
  code_hash   TEXT NOT NULL,
  created_at  INTEGER NOT NULL,
  tries       INTEGER NOT NULL DEFAULT 0,
  used        INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS login_asks (
  hash        TEXT PRIMARY KEY,
  nonce       TEXT NOT NULL UNIQUE,
  what        TEXT NOT NULL,
  state       INTEGER NOT NULL DEFAULT 0,
  created_at  INTEGER NOT NULL
);
CREATE TABLE IF NOT EXISTS sessions (
  hash        TEXT PRIMARY KEY,
  expires_at  INTEGER NOT NULL
);
