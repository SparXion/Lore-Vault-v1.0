# 417 Vault — Technical Architecture Readout

**Purely technical architecture of the full ecosystem: backend, desktop frontend, iOS client, and design intent.**

---

## 1. Ecosystem Overview

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                          417 VAULT ECOSYSTEM                                 │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌──────────────────┐    ┌──────────────────┐    ┌──────────────────┐       │
│  │  DESKTOP CLIENT  │    │   iOS CLIENT     │    │   CONTENT SOURCE  │       │
│  │  (Next.js)       │    │   (Swift/Xcode)  │    │   (449 folder)    │       │
│  │  localhost:3000  │    │   Native app     │    │   LORE_FOLDER     │       │
│  │  or :3001        │    │   Configurable   │    │   GROK_CHAT_      │       │
│  │                  │    │   base URL       │    │   SAVER_FOLDER    │       │
│  └────────┬─────────┘    └────────┬─────────┘    └────────┬──────────┘       │
│           │                       │                       │                 │
│           │  HTTPS                 │  HTTPS                │ Filesystem      │
│           │  CORS-aware            │                       │                 │
│           ▼                       ▼                       ▼                 │
│  ┌─────────────────────────────────────────────────────────────────────┐    │
│  │                     BACKEND (FastAPI)                                │    │
│  │                     localhost:8001 / :8002                           │    │
│  │                     or https://*.fly.dev                             │    │
│  ├─────────────────────────────────────────────────────────────────────┤    │
│  │  • RAG Engine (ChromaDB + Grok)                                      │    │
│  │  • WriteBack Engine (file I/O)                                        │    │
│  │  • File Watcher (optional, local only)                                │    │
│  │  • Indexer (batch + incremental)                                      │    │
│  └────────────────────────┬────────────────────┬──────────────────────────┘    │
│                           │                    │                              │
│                           ▼                    ▼                              │
│  ┌────────────────────────────┐    ┌────────────────────────────────────┐    │
│  │  ChromaDB                 │    │  xAI / Grok API                        │    │
│  │  (PersistentClient)       │    │  https://api.x.ai/v1/chat/completions│    │
│  │  ./chroma_db or /data     │    │  Bearer token, grok-3                │    │
│  └────────────────────────────┘    └────────────────────────────────────┘    │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 2. Component Inventory

| Component | Technology | Location | Role |
|-----------|------------|----------|------|
| **Backend API** | FastAPI, Python 3.12+ | `backend/` | REST API, RAG, indexing, writeback |
| **Desktop Frontend** | Next.js 15, React, TypeScript | `frontend/` | Browser UI, session management, query panel |
| **iOS Client** | Swift, Xcode (separate project) | External repo | Native mobile UI, same API contract |
| **Vector Store** | ChromaDB | `CHROMA_DB_PATH` | Semantic embeddings, collection `417_lore` |
| **Embeddings** | sentence-transformers | Local inference | `all-MiniLM-L6-v2` |
| **LLM** | xAI Grok | API | `grok-3`, chat completions |
| **Content Source** | Markdown files | `LORE_FOLDER`, `GROK_CHAT_SAVER_FOLDER` | Lore docs, Grok exports |

---

## 3. Domain Model

### 3.1 Core Entities

```
Lore
├── id: implied by file path
├── source: lore | grok_conversation
├── canon_status: active | archived | reference
├── file_path: relative path
├── content: markdown-derived plain text
└── chunks: [Chunk] (derived via chunking)

Chunk
├── id: {path_hash}_{index} or grok_{path_hash}_{index}
├── content: text slice (500 chars, 100 overlap)
├── metadata: { source_file, file_hash, chunk_index, total_chunks, canon_status, source_type, ... }
├── embedding: vector (384d, all-MiniLM-L6-v2)
└── score / distance: similarity measure

Session (client-side)
├── id: session_{timestamp}
├── name: user-defined
├── queryHistory: [QueryHistoryItem]
├── totalCost: number
└── queryCount: number

QueryHistoryItem
├── id: timestamp
├── query: string
├── response: { response, sources, chunks_used, token_usage, cost, raw_chunks }
├── timestamp: number
└── cost?: number

GrokConversation (parsed)
├── metadata: { exported_date, grok_url, conversation_id }
├── conversations: [{ role, content }]
└── total_turns: number
```

### 3.2 Canon Hierarchy

Content is classified by folder path into three tiers:

| Status | Pattern examples | Semantic role |
|--------|------------------|---------------|
| **active** | `Active Development/`, `Story and Narrative/Canon Database/`, `Character Arcs/` | Current canon; highest priority |
| **archived** | `Development Archive/`, `Notes Archive/` | Historical; lower priority |
| **reference** | `Inspiration/`, `References/` | Supporting material; Grok exports default here |

Detection is path-based; patterns are matched longest-first. Unmatched paths default to `active`.

### 3.3 Source Types

| source_type | Origin | Indexing |
|-------------|--------|----------|
| `lore` | `LORE_FOLDER` markdown | Standard markdown extraction |
| `grok_conversation` | `GROK_CHAT_SAVER_FOLDER` markdown | GrokConversationParser (User/Grok turns) |

---

## 4. Data Flow

### 4.1 Indexing Pipeline

```
LORE_FOLDER (*.md) ──► LoreIndexer.index_folder()
     │                        │
     │                        ├─ extract_markdown_text() → plain text
     │                        ├─ chunk_text(500, 100) → Chunk[]
     │                        ├─ detect_canon_status(path) → active|archived|reference
     │                        └─ embedder.encode() → ChromaDB.upsert()
     │
GROK_CHAT_SAVER_FOLDER (*.md) ──► GrokConversationParser.parse_file()
     │                        │
     │                        ├─ _extract_metadata(), _extract_conversations()
     │                        ├─ chunk_text() → Chunk[] (source_type: grok_conversation)
     │                        └─ ChromaDB.upsert()
     │
     └────────────────────────► chroma_db (PersistentClient)
```

### 4.2 Query Pipeline (RAG)

```
Client (query) ──► POST /api/query { query, top_k? }
     │
     ▼
RAGEngine.query_grok()
     │
     ├─ retrieve(query, top_k)
     │     ├─ embedder.encode(query)
     │     ├─ collection.query(embeddings, n_results)
     │     └─ return chunks with score, distance
     │
     ├─ build context: "[1] chunk1\n\n[2] chunk2..."
     ├─ system_prompt: "Answer based on context. Cite [1], [2]."
     │
     └─ httpx.post(GROK_API_URL, { model: grok-3, messages: [...] })
           │
           ▼
     Response { response, sources, chunks_used, raw_chunks, token_usage, cost }
```

### 4.3 Writeback Pipeline

```
Client ──► POST /api/writeback { action, content, target_file?, filename?, tag }
     │
     ├─ action: "append" → append_to_file(LORE_FOLDER / target_file, content, tag)
     └─ action: "create" → create_new_file(folder, filename, content, tag)
           │
           ▼
     Filesystem: timestamp + tag in header, content appended/created
```

---

## 5. API Contract (HTTP)

All clients (desktop, iOS) use the same contract:

| Method | Path | Request | Response |
|--------|------|---------|----------|
| GET | `/` | — | `{ message, status }` |
| GET | `/health` | — | `{ status: "healthy" }` |
| POST | `/api/query` | `{ query: string, top_k?: int }` | `{ response, sources, chunks_used, raw_chunks?, token_usage?, cost? }` |
| GET | `/api/search` | `?query=&top_k=6` | `{ chunks: [{ id, content, metadata, score, distance }], count }` |
| GET | `/api/stats` | — | `{ total_chunks, lore_chunks, grok_conversation_chunks, collection_name }` |
| POST | `/api/writeback` | `{ action, content, target_file?, target_folder?, filename?, tag }` | `{ status, message, file_path? }` |

No auth headers today. Optional future: `Authorization: Bearer <API_KEY>` or `X-API-Key`.

---

## 6. Client Architectures

### 6.1 Desktop (Next.js)

- **Stack**: Next.js 15 App Router, React, TypeScript, Tailwind
- **State**: `localStorage` for sessions (`417_vault_sessions`, `417_vault_current_session`)
- **API base**: Hardcoded `http://localhost:8002` (configurable per build)
- **Components**:
  - `QueryPanel`: input, history, submit
  - `ResponsePanel`: display response, sources, writeback
  - `StatsPanel`: polls `/api/stats` every 5s
  - `CostPanel`: derives totals from `queryHistory`
  - `SessionManager`: CRUD sessions, switch session
- **Writeback**: `action: "create"`, `filename: grok_response_{timestamp}.md`, `tag: "canon"`

### 6.2 iOS (Swift, External Project)

- **Contract**: Same paths, methods, JSON shapes as above
- **Base URL**: Configurable (local or Fly.io)
- **Assumed behavior**: Same query/search/stats/writeback flows; native UI and storage

---

## 7. Configuration Matrix

| Env Var | Purpose | Default | Required |
|---------|---------|---------|----------|
| `GROK_API_KEY` | xAI Bearer token | — | Yes (for /api/query) |
| `LORE_FOLDER` | Lore markdown root | User path | For indexing |
| `CHROMA_DB_PATH` | ChromaDB directory | `./chroma_db` | No |
| `GROK_MODEL` | LLM model | `grok-3` | No |
| `GROK_API_URL` | xAI endpoint | `https://api.x.ai/v1/chat/completions` | No |
| `GROK_CHAT_SAVER_FOLDER` | Grok exports path | User path or `/disabled` | No |
| `ADDITIONAL_FOLDERS` | Extra watch paths | — | No |
| `CORS_ORIGINS` | Allowed origins | `*` | Prod: restrict |

---

## 8. File Watcher (Local Only)

- **Role**: Incremental indexing when lore or Grok files change
- **Mechanism**: `watchdog` on `LORE_FOLDER`, `GROK_CHAT_SAVER_FOLDER`, `ADDITIONAL_FOLDERS`
- **Behavior**: Debounce 2s, hash-based change detection, upsert/delete chunks
- **Scope**: Desktop/local backend only; no effect on Fly.io (folders absent)

---

## 9. Holistic Design Intent

### 9.1 Primary Goal

**417 Vault is a RAG-powered AI co-author for the 417 Universe fiction project.**

It connects:

1. **Canon lore** (characters, world-building, narrative) in markdown
2. **Grok conversation exports** as supplemental reference
3. **Grok (xAI) LLM** to answer questions and generate text grounded in that content

### 9.2 Design Principles

1. **Canon-aware retrieval**: Folder-based `canon_status` (active > archived > reference) informs what is trusted. Search can prioritize active canon; full ranking could use this later.
2. **Single source of truth**: Lore stays in markdown; ChromaDB is a search index, not a replacement store.
3. **Writeback loop**: AI outputs can be written back into lore, closing the “co-author” loop.
4. **Multi-client**: Desktop and iOS share the same backend so behavior is identical.
5. **Local-first, cloud-ready**: Local development uses filesystem paths; hosted deploys use pre-built ChromaDB or a persistent volume.

### 9.3 User Workflow

1. Author organizes lore in `449` (active / archived / reference).
2. Run `python indexer.py` (or rely on file watcher locally).
3. Query from desktop or iOS: “What is Jak’s arc in Act II?” → RAG retrieves chunks → Grok answers with citations.
4. Optionally write back strong responses into Canon Database via `/api/writeback`.
5. Re-index when lore changes (or let file watcher do it locally).

---

## 10. Deployment Modes

| Mode | Backend | ChromaDB | Content | Clients |
|------|---------|----------|---------|---------|
| **Local** | `uvicorn` on Mac | `./chroma_db` | `LORE_FOLDER` on disk | localhost:3000, iOS simulator |
| **Hosted (Fly.io)** | Docker, port 8080 | `/data/chroma_db` volume | Pre-indexed or seeded | HTTPS URL, iOS device |

---

## 11. Dependency Summary

**Backend**: `fastapi`, `uvicorn`, `python-dotenv`, `chromadb`, `sentence-transformers`, `httpx`, `pydantic`, `watchdog`, `markdown`, `beautifulsoup4`, `numpy<2`

**Frontend**: `next`, `react`, `lucide-react`, Tailwind

**External**: xAI Grok API (HTTPS)

---

*Document generated from repo inspection. iOS client details inferred from API contract; Swift implementation lives in a separate Xcode project.*
