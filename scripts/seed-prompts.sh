#!/usr/bin/env bash
# Owner: @obs-platform
# Seed the prompt_registry Postgres database with sample prompt templates.
set -euo pipefail

: "${PG_HOST:?Set PG_HOST (e.g. pg-llm-obs-dev.postgres.database.azure.com)}"
: "${PG_USER:=pgadmin}"
: "${PG_DB:=prompt_registry}"

log() { printf "\033[36m[seed]\033[0m %s\n" "$*"; }

log "creating prompts table if not exists"
psql "host=${PG_HOST} dbname=${PG_DB} user=${PG_USER} sslmode=require" <<'SQL'
CREATE TABLE IF NOT EXISTS prompts (
  id          SERIAL PRIMARY KEY,
  name        TEXT NOT NULL,
  version     INT NOT NULL DEFAULT 1,
  template    TEXT NOT NULL,
  author      TEXT NOT NULL DEFAULT '@obs-platform',
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (name, version)
);

INSERT INTO prompts (name, version, template, author)
VALUES
  ('summarize', 1, 'Summarize the following text in {max_sentences} sentences:\n\n{text}', '@obs-platform'),
  ('translate', 1, 'Translate the following text from {source_lang} to {target_lang}:\n\n{text}', '@obs-platform'),
  ('classify',  1, 'Classify the user intent in this message into one of: {categories}.\n\nMessage: {text}\n\nCategory:', '@obs-platform'),
  ('eval-faithfulness', 1, 'Rate faithfulness 0-10 for the RESPONSE given the PROMPT.\n\nPROMPT: {prompt}\nRESPONSE: {completion}\n\nScore:', '@obs-platform')
ON CONFLICT DO NOTHING;
SQL

log "seed complete — $(psql "host=${PG_HOST} dbname=${PG_DB} user=${PG_USER} sslmode=require" -tAc 'SELECT count(*) FROM prompts') prompts in registry"
