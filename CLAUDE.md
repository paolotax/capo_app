# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this app does

Single-user Rails 8.2 app (Ruby 3.4.7, SQLite, Hotwire). The "boss" uploads a national textbook-adoption file; the app parses it and renders market-share rankings by `classe` (1–5) × `materia` (subject), both per-title and per-publisher. Italian domain language is used throughout the code (`caricamento`, `materia`, `righe_capo`, `classifica`).

The fixture `test/fixtures/files/sample_capo.txt` is the canonical sample input. The column-by-column contract of the upload formats lives in `docs/plans/2026-04-25-classifiche-capo-design.md`.

## Commands

```bash
bin/setup                                  # idempotent: bundle, db:prepare, log/tmp clear, then bin/dev
bin/dev                                    # foreman-less Procfile.dev runner (rails s + tailwindcss --watch)
bin/rails test                             # unit/integration
bin/rails test:system                      # Capybara + Selenium
bin/rails test test/services/caricamento_capo/parser_test.rb           # single file
bin/rails test test/services/caricamento_capo/parser_test.rb:42        # single test by line
bin/rubocop                                # rails-omakase style
bin/brakeman                               # security scan
bin/bundler-audit                          # gem CVE scan
```

The Tailwind build output (`app/assets/builds/tailwind.css`) is gitignored except for the directory itself — Propshaft needs the dir to exist at boot.

## Architecture

### Ingestion pipeline (`app/services/caricamento_capo/`)

This is the core of the app. The upload flow is:

1. `CaricamentiController#create` writes the upload to `tmp/uploads/` and hands it to `CaricamentoCapo::Importer`.
2. `Importer` opens a transaction, creates a new `Caricamento`, calls `Parser`.
3. `Parser` delegates to `Detector` which sniffs the format from the first non-empty line:
   - `:fixed_width` — exactly 264 bytes with `*` sentinels at byte offsets 249 and 263 → `Parsers::FixedWidth`
   - `:tab`         — line contains `\t` → `Parsers::Tab` (decodes Windows-1252; see commit 07e1d01)
4. `Importer` builds/caches `Materia` records (auto-creating placeholders for unknown `codice`), then bulk-inserts `RigaCapo` rows via `insert_all!`.
5. **Single-snapshot invariant:** after a successful import, `Importer` deletes every other `Caricamento` so the DB only ever holds the latest upload. Don't add features that assume multiple caricamenti coexist.
6. Failures in the controller go to Sentry with `filename`/`content_type`/`size` extras.

When adding a new file format, add a parser under `app/services/caricamento_capo/parsers/`, register it in `Parser#strategy_for`, and teach `Detector` to recognize it. Each parser must return an array of row hashes with the shape consumed by `Importer#build_riga_attrs`.

### Rankings (`app/queries/`)

Two query objects compute the rankings off `RigaCapo`, both filtered by `classe` + `materia` and weighted by `SUM(sezioni)`:

- `ClassificaQuery` — groups by ISBN/title (per-book ranking).
- `ClassificaEditoreQuery` — groups by `editore` (per-publisher ranking).

Both attach a `"quota"` percentage in Ruby after the SQL aggregation. `ClassifficheController#show` lists the `(classe, materia)` pairs that actually have data and views call the query objects per pair.

### Routes / auth

The routing surface is intentionally tiny: `resources :caricamenti, only: %i[new create destroy]`, `resource :classifica, only: :show`, root → classifiche. Empty DB → redirect to `/caricamenti/new`.

`ApplicationController` enables `http_basic_authenticate_with` **only in production**, sourcing `APP_USERNAME` / `APP_PASSWORD` from ENV (with dev defaults in code). Sentry initialization (`config/initializers/sentry.rb`) is also production-only and bails if `SENTRY_DSN` is unset.

## Deployment

This project deploys via **Once**, not raw Kamal. See the saved memory `project_capo_app_deploy.md` for the image source, hosts, and the `once update` flow after pushing to `main`. The Kamal/Dockerfile stack is still in the repo because Once consumes the same container image. Required production ENV: `APP_USERNAME`, `APP_PASSWORD`, `RAILS_MASTER_KEY`, optionally `SENTRY_DSN`.

## Conventions

- Models, tables, and domain terms are Italian — don't anglicize when extending.
- Rails uses **edge main** (`gem "rails", github: "rails/rails", branch: "main"`); occasionally things break on a `bundle update`.
- Storage stack is all SQLite + Solid (cache/queue/cable). No Redis, no Postgres.
- Specs live under `test/` (Minitest), with subdirectories mirroring `app/` (`test/services/caricamento_capo/...`).
