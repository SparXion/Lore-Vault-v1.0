# PULSE — Cursor Build Prompt
## Private Intelligence Ecosystem for Executive Leadership

---

## WHAT WE ARE BUILDING

PULSE is a private, bespoke intelligence ecosystem for executives and organizational leaders. It captures knowledge in the field (voice, notes, documents, interviews), processes it into a living semantic database, and surfaces synthesized insights on demand — from any device, with zero technical setup for the end user.

The system has three layers:
- **CREATE** — Mobile app (iOS/Android): voice recording, auto-transcription, note entry, document upload
- **PROCESS** — Backend: auto-chunking, embedding, hybrid search indexing, AI synthesis
- **ACT** — Desktop app (macOS) + Mobile query interface: natural language Q&A, pattern surfacing, strategic briefs

The defining characteristic: **the end user (executive) does nothing technical.** They speak, type notes, upload files. Everything else is invisible.

---

## DOMAIN MODEL

### Core Entities

```
Organization
  id: uuid
  name: string
  created_at: timestamp

User
  id: uuid
  organization_id: uuid (FK → Organization)
  name: string
  email: string
  role: enum [EXECUTIVE, CONTRIBUTOR, CURATOR, ADMIN]
  created_at: timestamp

Corpus
  id: uuid
  organization_id: uuid (FK → Organization)
  name: string
  description: string
  created_at: timestamp
  updated_at: timestamp

Document
  id: uuid
  corpus_id: uuid (FK → Corpus)
  created_by: uuid (FK → User)
  title: string
  source_type: enum [VOICE_RECORDING, TRANSCRIPT, NOTE, UPLOAD, INTERVIEW]
  raw_content: text
  file_path: string (nullable — for uploaded files)
  audio_path: string (nullable — for recordings)
  status: enum [PENDING, PROCESSING, INDEXED, FAILED]
  canon_status: enum [ACTIVE, ARCHIVED, REFERENCE]
  created_at: timestamp
  updated_at: timestamp

Chunk
  id: uuid
  document_id: uuid (FK → Document)
  corpus_id: uuid (FK → Corpus)
  content: text
  embedding: vector(384)
  chunk_index: int
  total_chunks: int
  metadata: jsonb
  created_at: timestamp

Tag
  id: uuid
  corpus_id: uuid (FK → Corpus)
  label: string
  source: enum [AUTO, MANUAL]

DocumentTag
  document_id: uuid (FK → Document)
  tag_id: uuid (FK → Tag)

QuerySession
  id: uuid
  user_id: uuid (FK → User)
  corpus_id: uuid (FK → Corpus)
  title: string (auto-generated or user-set)
  created_at: timestamp

Query
  id: uuid
  session_id: uuid (FK → QuerySession)
  user_id: uuid (FK → User)
  query_text: text
  response_text: text
  chunks_used: int
  sources: jsonb
  token_usage: jsonb
  created_at: timestamp

Insight
  id: uuid
  corpus_id: uuid (FK → Corpus)
  created_by: uuid (FK → User)
  content: text
  linked_documents: uuid[] (array of Document IDs)
  linked_tags: uuid[] (array of Tag IDs)
  created_at: timestamp
  updated_at: timestamp
```

---

## ARCHITECTURE

### System Overview

```
[Mobile App — React Native]
    ↓ voice/notes/uploads
[API Gateway — FastAPI]
    ↓
[Processing Pipeline]
    ├── Transcription (Whisper API)
    ├── Chunking (500 chars, 100 overlap)
    ├── Embedding (all-MiniLM-L6-v2 → upgrade: nomic-embed-text)
    └── Indexing → [PostgreSQL + pgvector + tsvector]
    ↓
[Hybrid Search Engine]
    ├── Vector similarity (cosine, HNSW index)
    ├── Full-text search (tsvector)
    └── Reciprocal Rank Fusion (RRF)
    ↓
[LLM Synthesis — Claude/Grok API]
    ↓
[Response with citations]
    ↓
[Desktop App — SwiftUI macOS] + [Mobile Query — React Native]
```

### Tech Stack

| Layer | Technology | Notes |
|---|---|---|
| Mobile | React Native (Expo) | iOS + Android, single codebase |
| Desktop | SwiftUI (macOS) | Existing Vault foundation |
| Backend API | FastAPI (Python) | Existing Vault foundation |
| Database | PostgreSQL + pgvector + tsvector | Hybrid search |
| Embedding | sentence-transformers/all-MiniLM-L6-v2 | Upgrade path: nomic-embed-text |
| Transcription | OpenAI Whisper API | Server-side, high accuracy |
| LLM Synthesis | Anthropic Claude / xAI Grok | Configurable per client |
| Auth | Supabase Auth | JWT, role-based |
| File Storage | Cloudflare R2 (S3-compatible) | Audio files, uploaded documents |
| Hosting | Railway or Render | Simple deployment |
| Local option | Ollama | Fully offline LLM fallback |

---

## API ENDPOINTS

### Documents
```
POST   /api/documents/upload          # Upload file (PDF, DOCX, TXT)
POST   /api/documents/note            # Create text note
POST   /api/documents/recording       # Upload audio recording
GET    /api/documents                 # List documents for corpus
GET    /api/documents/{id}            # Get single document
DELETE /api/documents/{id}            # Remove document
```

### Processing
```
POST   /api/process/{document_id}     # Trigger manual reindex
GET    /api/process/status/{id}       # Check processing status
```

### Search + Query
```
GET    /api/search?query=&top_k=      # Hybrid semantic search
POST   /api/query                     # RAG: search + LLM synthesis
  body: { query: string, top_k: int, corpus_id: uuid }
```

### Insights
```
POST   /api/insights                  # Create manual insight
GET    /api/insights                  # List insights for corpus
PATCH  /api/insights/{id}             # Update insight
```

### Sessions
```
GET    /api/sessions                  # List query sessions
POST   /api/sessions                  # Create new session
GET    /api/sessions/{id}/queries     # Get query history for session
```

### Corpus + Users
```
GET    /api/corpus                    # List corpora for org
POST   /api/corpus                    # Create corpus
GET    /api/users                     # List users for org
POST   /api/users/invite              # Invite contributor
```

### Health + Stats
```
GET    /health                        # Service health
GET    /api/stats                     # Corpus stats (chunks, docs, users)
```

---

## USER ROLES + PERMISSIONS

| Action | EXECUTIVE | CONTRIBUTOR | CURATOR | ADMIN |
|---|---|---|---|---|
| Query corpus | ✓ | ✓ | ✓ | ✓ |
| Create note/recording | ✗ | ✓ | ✓ | ✓ |
| Upload document | ✗ | ✓ | ✓ | ✓ |
| Approve/archive documents | ✗ | ✗ | ✓ | ✓ |
| Create insights | ✗ | ✓ | ✓ | ✓ |
| Manage users | ✗ | ✗ | ✗ | ✓ |
| Configure corpus | ✗ | ✗ | ✗ | ✓ |

---

## MOBILE APP — SCREEN ARCHITECTURE

```
Tab 1: CAPTURE
  ├── Big red "Record" button (voice)
  ├── "New Note" (text entry)
  ├── "Upload File" (document picker)
  └── "New Interview" (structured template)
      └── Fields: Who, Context, Key Quotes, Observations, Date

Tab 2: LIBRARY
  ├── Recent documents
  ├── Filter by type / tag / date
  └── Document detail view

Tab 3: ASK
  ├── Query input
  ├── Response with citations
  └── Session history

Tab 4: INSIGHTS
  ├── My insights
  ├── Create insight
  └── Link to source documents
```

---

## DESKTOP APP — SCREEN ARCHITECTURE (SwiftUI)

```
Sidebar:
  ├── Sessions (query history)
  ├── Documents
  ├── Insights
  └── Settings

Main Area:
  ├── Search tab (hybrid search, result cards with scores)
  ├── Ask tab (RAG query, LLM response, source citations)
  └── Document detail (full content, inline queries)

Settings:
  ├── API endpoint URL
  ├── LLM provider (Claude / Grok / Ollama)
  ├── API keys
  └── Corpus selection
```

---

## PROCESSING PIPELINE — IMPLEMENTATION NOTES

### Transcription
```python
# Use OpenAI Whisper API
# POST audio file → get transcript text
# Attach transcript as document content
# Store original audio in R2 for reference
```

### Chunking Strategy
```python
chunk_size = 500        # characters
chunk_overlap = 100     # characters
# Use RecursiveCharacterTextSplitter (LangChain) or custom
# Preserve sentence boundaries where possible
# Store chunk_index and total_chunks for context reconstruction
```

### Embedding
```python
# Model: sentence-transformers/all-MiniLM-L6-v2 (current)
# Upgrade: nomic-ai/nomic-embed-text-v1.5 (better quality, free)
# Dimension: 384 (MiniLM) or 768 (nomic)
# Run locally on server — no external API call needed
```

### Hybrid Search + RRF
```python
# 1. Vector similarity search (pgvector cosine)
# 2. Full-text search (PostgreSQL tsvector/tsquery)
# 3. Reciprocal Rank Fusion:
#    score = Σ 1/(k + rank_i) for each result list
#    k = 60 (standard RRF constant)
# 4. Return top_k fused results
```

### LLM Synthesis Prompt Pattern
```
System: You are a private research assistant. Answer only from the provided context. 
        Always cite which document your answer comes from. 
        If the answer is not in the context, say so — do not speculate.

Context: [top_k chunks with source labels]

Question: [user query]
```

---

## DATABASE SCHEMA (PostgreSQL)

```sql
-- Enable pgvector
CREATE EXTENSION IF NOT EXISTS vector;

-- Organizations
CREATE TABLE organizations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  created_at TIMESTAMPTZ DEFAULT now()
);

-- Users
CREATE TABLE users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id UUID REFERENCES organizations(id),
  name TEXT NOT NULL,
  email TEXT UNIQUE NOT NULL,
  role TEXT CHECK (role IN ('EXECUTIVE','CONTRIBUTOR','CURATOR','ADMIN')),
  created_at TIMESTAMPTZ DEFAULT now()
);

-- Corpora
CREATE TABLE corpora (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  organization_id UUID REFERENCES organizations(id),
  name TEXT NOT NULL,
  description TEXT,
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);

-- Documents
CREATE TABLE documents (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  corpus_id UUID REFERENCES corpora(id),
  created_by UUID REFERENCES users(id),
  title TEXT,
  source_type TEXT CHECK (source_type IN ('VOICE_RECORDING','TRANSCRIPT','NOTE','UPLOAD','INTERVIEW')),
  raw_content TEXT,
  file_path TEXT,
  audio_path TEXT,
  status TEXT DEFAULT 'PENDING' CHECK (status IN ('PENDING','PROCESSING','INDEXED','FAILED')),
  canon_status TEXT DEFAULT 'ACTIVE' CHECK (canon_status IN ('ACTIVE','ARCHIVED','REFERENCE')),
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);

-- Chunks (with vector embeddings)
CREATE TABLE chunks (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  document_id UUID REFERENCES documents(id) ON DELETE CASCADE,
  corpus_id UUID REFERENCES corpora(id),
  content TEXT NOT NULL,
  embedding vector(384),
  chunk_index INT,
  total_chunks INT,
  metadata JSONB DEFAULT '{}',
  tsvector_content TSVECTOR GENERATED ALWAYS AS (to_tsvector('english', content)) STORED,
  created_at TIMESTAMPTZ DEFAULT now()
);

-- Vector similarity index
CREATE INDEX chunks_embedding_idx ON chunks 
  USING hnsw (embedding vector_cosine_ops);

-- Full-text search index
CREATE INDEX chunks_fts_idx ON chunks 
  USING gin (tsvector_content);

-- Insights
CREATE TABLE insights (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  corpus_id UUID REFERENCES corpora(id),
  created_by UUID REFERENCES users(id),
  content TEXT NOT NULL,
  linked_documents UUID[],
  linked_tags UUID[],
  created_at TIMESTAMPTZ DEFAULT now(),
  updated_at TIMESTAMPTZ DEFAULT now()
);

-- Query sessions
CREATE TABLE query_sessions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES users(id),
  corpus_id UUID REFERENCES corpora(id),
  title TEXT,
  created_at TIMESTAMPTZ DEFAULT now()
);

-- Queries
CREATE TABLE queries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id UUID REFERENCES query_sessions(id),
  user_id UUID REFERENCES users(id),
  query_text TEXT NOT NULL,
  response_text TEXT,
  chunks_used INT,
  sources JSONB,
  token_usage JSONB,
  created_at TIMESTAMPTZ DEFAULT now()
);
```

---

## BUILD SEQUENCE

### Phase 1 — Foundation (NOW)
- [ ] Harden existing Vault backend (FastAPI + ChromaDB)
- [ ] Get lore corpus fully indexed and queryable
- [ ] Stable desktop app (SwiftUI)

### Phase 2 — Production Backend
- [ ] Migrate to PostgreSQL + pgvector
- [ ] Implement hybrid search (tsvector + pgvector + RRF)
- [ ] Add Supabase Auth (JWT, roles)
- [ ] Deploy to Railway/Render
- [ ] Multi-corpus support

### Phase 3 — Mobile Create
- [ ] React Native app (Expo)
- [ ] Voice recording + Whisper transcription
- [ ] Note entry + document upload
- [ ] Structured interview template
- [ ] Auto-sync to backend

### Phase 4 — Process Layer
- [ ] Auto-tagging (LLM extracts themes/names)
- [ ] Per-document AI summary on index
- [ ] Contradiction detection between documents
- [ ] Pattern surfacing across corpus

### Phase 5 — Act Layer (Executive Interface)
- [ ] Clean query UI (mobile + desktop)
- [ ] Strategic brief generation
- [ ] Export to PDF/markdown
- [ ] Session management

---

## WHAT TO BUILD FIRST IN THIS SESSION

Start with the FastAPI backend migration from ChromaDB to PostgreSQL + pgvector.

1. Set up PostgreSQL locally with pgvector extension
2. Create the schema above (documents, chunks, corpora tables minimum)
3. Rewrite the indexer to write to pgvector instead of ChromaDB
4. Implement hybrid search: vector similarity + tsvector + RRF
5. Keep the same API contract (/health, /api/search, /api/query, /api/stats)
6. Verify existing SwiftUI desktop app still works against new backend

The existing Vault codebase is in `417-vault/backend/`. 
Reference implementation: `2026-0315-Vault-API-Reference.py`
Current DB: ChromaDB at `./chroma_db/`
Target DB: PostgreSQL + pgvector

Do not change the API contract. Only change the backend implementation.
