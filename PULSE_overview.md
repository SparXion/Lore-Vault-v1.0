# PULSE — Project Overview
## Private Intelligence Ecosystem for Executive Leadership

---

## WHAT THIS IS

PULSE is a private, bespoke knowledge intelligence system. It captures knowledge in the field (voice recordings, notes, documents, interviews), processes it automatically into a searchable semantic database, and lets any authorized user query the living corpus in plain language — from desktop or mobile — with zero technical setup for the end user.

**The core promise:** Drop a file in a folder. Ask a question. That's the entire user interface.

**The proof of concept:** A working version called Vault 417 already exists, built for a 9-book epic fantasy series — 3.5 million words, 6 years of lore, queryable in under a second.

### Naming (internal vs external)

- **PULSE** — client-facing name for the full ecosystem (capture → process → query). Use this when describing the product to others.
- **Vault / Vault 417 / Project 417 Vault** — the first end-to-end implementation (lore corpus + macOS app + API). Same lineage as PULSE, not a competing product.

---

## THE THREE LAYERS

```
CREATE  →  PROCESS  →  ACT
```

**CREATE (Mobile App — React Native)**
- Voice recording in the field
- Auto-transcription via Whisper API
- Manual note entry
- Document/file upload (PDF, DOCX, TXT)
- Structured interview capture template

**PROCESS (Backend — FastAPI/Python — invisible to user)**
- Auto-chunking (500 char segments, 100 char overlap)
- Embedding (sentence-transformers, meaning vectors)
- Hybrid indexing (pgvector semantic + tsvector keyword)
- Auto-tagging and summarization per document
- File watcher for automatic re-indexing

**ACT (Desktop App — SwiftUI macOS + Mobile query)**
- Natural language Q&A with source citations
- Hybrid keyword + semantic search
- Session management with query history
- Strategic brief generation
- Pattern surfacing across corpus

---

## CURRENT STATE (Vault 417 — the POC)

Already built and working:

- **SwiftUI desktop app** (macOS) — search + ask tabs, session management, settings
- **FastAPI backend** (Python) — 4 endpoints: /health, /api/search, /api/query, /api/stats
- **ChromaDB** — current vector database (local, semantic search)
- **all-MiniLM-L6-v2** — current embedding model (384 dimensions)
- **Grok/Claude API** — LLM synthesis layer (configurable via .env)
- **File watcher** — auto-reindexing on new documents
- **Grok conversation parser** — custom parser for conversation transcripts

**File locations (this repository):**
- **Desktop app:** `Project 417 Vault/` (Xcode project)
- **API reference script (runnable contract sketch):** `2026-0315-Vault-API-Reference.py` (repo root; SQLite + sqlite-vss in the script, not Chroma)

**May live outside this clone (your lore / production setup):**
- Full FastAPI service + **ChromaDB** tree (e.g. `417-vault/backend/`, `./chroma_db/`) if that is where you run the stack today. When this repo is the single source of truth, fold that backend into something like `services/api/` and update this list once.

---

## TARGET ARCHITECTURE

### Tech Stack

| Layer | Technology |
|---|---|
| Mobile app | React Native (Expo) |
| Desktop app | SwiftUI (macOS) — existing |
| Backend API | FastAPI (Python) — existing, extend |
| Vector DB | PostgreSQL + pgvector (upgrade from ChromaDB) |
| Full-text search | PostgreSQL tsvector (native) |
| Hybrid fusion | Reciprocal Rank Fusion (RRF) |
| Embedding model | all-MiniLM-L6-v2 → nomic-embed-text (upgrade path) |
| Transcription | OpenAI Whisper API |
| LLM synthesis | Claude API / Grok API (configurable) |
| Auth | Supabase Auth (JWT, role-based) |
| File storage | Cloudflare R2 (S3-compatible, audio + docs) |
| Hosting | Railway or Render |
| Local LLM option | Ollama (fully offline fallback) |

### Database (PostgreSQL)

Core tables:
- `organizations` — top-level client entity
- `users` — with roles: EXECUTIVE, CONTRIBUTOR, CURATOR, ADMIN
- `corpora` — named knowledge bases per organization
- `documents` — all ingested content with source_type and status
- `chunks` — 500-char passages with **vector columns sized to the active embedding model** (see **Embedding model lock** below) + tsvector
- `insights` — user-created synthesis notes linked to documents
- `query_sessions` — named conversation contexts
- `queries` — full query/response history with token usage

Key indexes:
- HNSW index on `chunks.embedding` for fast vector similarity
- GIN index on `chunks.tsvector_content` for full-text search

---

## API CONTRACT (do not break this)

The existing SwiftUI app depends on these exact endpoints:

```
GET  /health              → {"status": "healthy"}
GET  /api/search?query=&top_k=   → {chunks: [...], count: N}
POST /api/query           → {response, sources, chunks_used, token_usage, cost}
GET  /api/stats           → {total_chunks, active_chunks, unique_files, ...}
```

New endpoints to add (don't break existing):
```
POST /api/documents/upload
POST /api/documents/note
POST /api/documents/recording
POST /api/insights
GET  /api/insights
GET  /api/sessions
GET  /api/sessions/{id}/queries
```

### Response shapes & client alignment

**Source of truth for Phase 1:** whatever JSON the **desktop app’s configured backend** actually returns today. The repo’s **`2026-0315-Vault-API-Reference.py`** implements one concrete shape; production may differ until everything is unified.

**Reference implementation (search)** — `GET /api/search?query=&top_k=` returns JSON equivalent to:

- `chunks`: array of `{ id, content, metadata: { file_path, file_name, canon_status, chunk_index, total_chunks, source_type, file_hash }, score?, distance? }`
- `count`: number of chunks returned (in reference, equals `len(chunks)`)

**Reference implementation (query)** — `POST /api/query` body `{ "query", "top_k"? }`; response includes at least `response`, `sources`, `chunks_used`, optional `raw_chunks`, `token_usage`, `cost`.

**Reference implementation (stats)** — `GET /api/stats` → `total_chunks`, `active_chunks`, `archived_chunks`, `reference_chunks`, `unique_files`, `collection_name`.

**Client alignment:** Swift `Codable` models under `Project 417 Vault/Models/` **must match** the deployed API. If they differ from the reference script or from production, treat that as **work to do in Phase 1** (either adjust the client or the backend) so decoding and the contract stay honest.

---

## USER ROLES

| Role | Can do |
|---|---|
| EXECUTIVE | Query only — no creation, no admin |
| CONTRIBUTOR | Create notes, recordings, uploads |
| CURATOR | Approve/archive documents, all contributor actions |
| ADMIN | Full access, user management, corpus config |

---

## BUILD PHASES — WORKING CONTRACT

Use this as the build contract: **one active phase at a time**; anything that belongs later goes on the backlog with a phase label.

**Non-negotiable:** Do not break the existing four-endpoint API contract until a later phase explicitly defines a versioned migration (see **API contract** above).

### Phase 1 — Single-tenant data plane (backend swap, same product)

**Goal:** Replace ChromaDB with PostgreSQL + pgvector, add tsvector and RRF-style hybrid retrieval, while preserving the four existing endpoints in behavior from the Swift app’s perspective.

**Done when:** Desktop app works unchanged against Postgres; lore corpus reindexed and verified; hybrid search matches or beats current relevance on an agreed sample query set.

*Tactical steps:* see **Immediate build priority** below.

### Phase 2 — Ingestion API (API-first, desktop unchanged)

**Goal:** Add the new document/note/recording routes without changing the old ones; wire them through the same chunking/embedding/indexing pipeline — including **text extraction and normalization** for PDF/DOCX (and clear failure reporting when a file cannot be parsed).

**Done when:** New corpus content can be created via API and appears immediately in `/api/search` and `/api/query`; desktop remains a first-class client.

### Phase 3 — Identity, roles, and multi-corpus (platform shell)

**Goal:** Supabase Auth (JWT) plus org/user/corpus model per the schema sketch; enforce roles on new endpoints first, then thread through existing endpoints with a migration story (e.g. default org/corpus for legacy desktop).

**Done when:** Two users can share one deployment with different permissions; corpora are isolated; query history can live in `query_sessions` / `queries` as specified.

### Phase 4 — CREATE on mobile (Expo)

**Goal:** React Native app for voice → Whisper, notes, uploads; same FastAPI surface; optional R2 for blobs when you outgrow laptop-folder semantics.

**Done when:** A contributor can capture in the field and see results on desktop without manual file copying.

### Phase 5 — PROCESS intelligence + executive ACT

**Goal:** Auto-tagging, summarization, contradiction/pattern surfacing on the process side; strategic briefs, exports, richer insight objects on the ACT side (desktop + mobile query parity where it matters).

**Done when:** The loop is not just Q&A but curated synthesis tied to sources — aligned with bespoke intelligence positioning.

### Phase 6 — Pilot hosting, object storage, offline option (defer until needed)

**Goal:** Deploy API + Postgres to **Railway or Render**; optional **Cloudflare R2** for audio/doc blobs; document **Ollama** as an offline LLM path for suitable deployments.

**Done when:** At least one non-laptop pilot runs end-to-end with secrets, backups, and a repeatable deploy story. Not on the critical path until mobile or a second user needs network access.

---

## IMMEDIATE BUILD PRIORITY

**Right now: migrate backend from ChromaDB to PostgreSQL + pgvector**

1. Set up PostgreSQL locally with pgvector extension
2. Create schema (documents + chunks tables minimum)
3. Rewrite indexer to embed into pgvector instead of ChromaDB
4. Add tsvector column to chunks (GENERATED ALWAYS AS)
5. Implement RRF hybrid search function
6. Keep exact same API contract — existing SwiftUI app must still work
7. Verify with existing lore corpus

**Do not change the API contract. Only change the backend implementation.**

---

## PHASE 1 VERIFICATION — GOLDEN QUERIES

Phase 1 **done when** includes an **agreed sample query set**. Populate this table from your lore corpus (start with ~10–30 rows; grow as needed).

| # | Query text | Expected signal (e.g. must cite file / theme / character) | Pass? |
|---|------------|-----------------------------------------------------------|-------|
| 1 | *TBD* | *TBD* | |
| 2 | *TBD* | *TBD* | |

Use the same set **before and after** the Postgres migration to compare retrieval quality (semantic + hybrid).

---

## ENGINEERING DECISIONS & DEFERRALS

- **Embedding model lock (Phase 1):** Stay on **all-MiniLM-L6-v2** and **384-dimensional** vectors until Postgres + hybrid search are validated. Switching to **nomic-embed-text** (or any other model) implies **new column dimension or new embedding column + full re-embed** — schedule as its own cutover, not mixed with the first DB migration.
- **Infrastructure:** Hosting, R2, and Ollama are **Phase 6** unless a pilot forces them earlier.

---

## OPERATIONS CHECKLIST (per bespoke deployment)

- **Secrets:** API keys (LLM, Whisper, Supabase), DB URL, R2 credentials — never in repo; use env or host secret store.
- **Backups:** PostgreSQL schedule + restore drill; object storage lifecycle if using R2.
- **Access:** Who has admin on DB, bucket, and auth — documented for the client handoff.

---

## BUSINESS CONTEXT

This is a bespoke service product — not a SaaS. Each deployment is purpose-built for one client: their corpus, their workflow, their questions. The executive receives a working system and does nothing technical. New documents dropped in a folder are indexed automatically. The system evolves on request.

Target clients: executives and organizational leaders who do significant primary research (field interviews, observations) and need private, queryable access to their accumulated knowledge — off enterprise networks, on their own hardware.

Revenue: engagement (research + interviews) + build fee (bespoke configuration) + retainer (ongoing evolution).

**Competitive position:** No existing tool does all three — field capture (mobile/voice), automatic processing into a living database, and bespoke private deployment. NotebookLM, Notion AI, Mem, Copilot, Glean — all either generic, static, cloud-dependent, or enterprise-only. PULSE is none of those things.

---

## KEY DESIGN PRINCIPLES

- **Privacy first** — local by default, data never leaves without explicit choice
- **Zero friction for end user** — complexity absorbed by the builder, not the client
- **Modular** — every component swappable (DB, embedding model, LLM, frontend)
- **Living corpus** — always current, auto-updating, never a static snapshot
- **API-first** — same backend serves desktop, mobile, and future interfaces
