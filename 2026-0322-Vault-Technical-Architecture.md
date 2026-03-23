# 417 Vault — Technical Architecture Readout

**Scope:** This document describes the **ecosystem** for the Vault product: the **Swift multiplatform client** in this repository (`Project 417 Vault`), the **417-vault FastAPI backend** (separate repo; summarized from your deployed design), and how they fit together. It is **technical only** — implementation truth where it lives in this repo, and **declared** contracts where the backend lives elsewhere.

---

## 1. Holistic design intent

| Intent | Technical expression |
|--------|----------------------|
| **Separation of concerns** | **Client** owns UX, session state, and transport configuration. **Server** owns corpus indexing, vector retrieval, and LLM orchestration. |
| **Contract-first integration** | The phone and desktop apps speak to the backend only through **HTTP JSON** (`/health`, `/api/search`, `/api/query`). No shared database or binary coupling. |
| **Deployment flexibility** | Backend may run **locally** (dev), on a **LAN host** (home lab), or **hosted** (e.g. Fly.io + volume + secrets). Clients point via **configurable base URL**. |
| **Offline-adjacent UX (optional)** | The Swift app may run an **on-device markdown index** (keyword scoring + extractive “Ask”) when `OnDeviceVaultStore` is enabled — **orthogonal** to production RAG; same UI surfaces, different data path. |
| **Demonstrability** | Same UI demonstrates **Search** (retrieval) and **Ask** (RAG answer + sources). Production path uses **real** embeddings + **Grok/xAI** on the server. |

---

## 2. Ecosystem map

```mermaid
flowchart TB
    subgraph clients [Swift clients - this repo]
        iOS[iOS / iPadOS / visionOS]
        macOS[macOS]
    end

    subgraph transport [Network]
        HTTPS[HTTPS or HTTP per environment]
    end

    subgraph backend [417-vault backend - separate repo]
        API[FastAPI - uvicorn]
        IDX[indexer.py]
        EMB[sentence-transformers - e.g. all-MiniLM-L6-v2]
        VEC[ChromaDB - CHROMA_DB_PATH]
        LLM[Grok xAI - chat completions]
    end

    subgraph corpus [Corpus source]
        LORE[LORE_FOLDER - markdown on disk / iCloud-synced path on Mac]
    end

    subgraph ops [Operations]
        DOCKER[Docker image]
        FLY[Fly.io app + volume + secrets]
    end

    iOS --> HTTPS
    macOS --> HTTPS
    HTTPS --> API
    API --> VEC
    API --> LLM
    IDX --> LORE
    IDX --> EMB
    IDX --> VEC
    DOCKER --> API
    FLY --> DOCKER
```

**Not in diagram:** User’s **iCloud Drive** is a **filesystem sync** target on the Mac for `LORE_FOLDER`; the **hosted API** does not mount iCloud directly unless you add sync/upload pipelines.

---

## 3. Logical layers

| Layer | Responsibility |
|-------|----------------|
| **Presentation** | SwiftUI: `SearchView`, `SettingsView`, `SessionManagerView`, sheets, `NavigationSplitView` (compact column behavior on phone). |
| **Application state** | `SessionManager` (sessions + query history), `APIClient` (base URL + calls), `OnDeviceVaultStore` (optional local corpus + import). |
| **API boundary** | `URLSession` → JSON encode/decode into DTOs matching FastAPI responses. |
| **Domain services (server)** | Indexing pipeline, embedding generation, Chroma persistence, RAG assembly, Grok call. |
| **Infrastructure (server)** | Process manager (`uvicorn`), container (`Dockerfile`), platform (`fly.toml`), secrets (`GROK_API_KEY`, …). |

---

## 4. Domain model

### 4.1 Client-side domain (this repository)

Entities are **persistent** where noted; **transient** for request/response cycles.

| Concept | Type / storage | Notes |
|---------|----------------|--------|
| **Session** | `Session` — `UserDefaults` JSON blob (`vault.sessions.v1`) | `id`, `name`, `updatedAt`, `queryCount`, `queryHistory[]`. |
| **QueryHistoryItem** | Embedded in `Session` | `id`, `query`, `timestamp`. |
| **Current session pointer** | `vault.currentSessionId` in `UserDefaults` | Drives which session receives new queries. |
| **Session archive** | `SessionArchive` (Codable) | Versioned export (`version`, `exportedAt`, `sessions`, `currentSessionId`) for backup/restore. |
| **API configuration** | `APIClient.baseURL` → `UserDefaults` (`vault.apiBaseURL`) | No secrets in client today; auth header not yet implemented. |
| **On-device mode flag** | `OnDeviceVaultStore.isOnDeviceMode` → `UserDefaults` (`vault.onDeviceMode`) | Default differs by platform in code (e.g. iOS vs macOS). |
| **Local imported markdown** | Files under Application Support (`VaultImportedMarkdown`) | Copied from user-selected Files / folder picker; chunked and indexed in memory on rebuild. |
| **VaultChunk (client DTO)** | Decoded from API or synthesized locally | Aligns with server chunk shape for UI reuse. |

**Client aggregate roots:** `SessionManager` (sessions lifecycle), `APIClient` (remote Vault), `OnDeviceVaultStore` (optional local Vault).

### 4.2 API contract domain (boundary DTOs)

Shared **vocabulary** between client and server (Swift structs mirror JSON).

| Operation | HTTP | Request | Response (conceptual) |
|-----------|------|---------|------------------------|
| Health | `GET /health` | — | `{ "status": "healthy" }` (not yet called by client). |
| Search | `GET /api/search?query=&top_k=` | Query string | `VaultSearchResponse`: `chunks[]`, `count`. |
| RAG query | `POST /api/query` | `VaultQueryRequest`: `query`, `top_k?` | `VaultQueryResponse`: `response`, `sources`, `chunks_used`, optional `raw_chunks`, `token_usage`, `cost`. |

**Chunk (retrieval unit)**

| Field | Role |
|-------|------|
| `id` | Stable chunk identifier. |
| `content` | Text used for display and RAG context. |
| `metadata` | `ChunkMetadata`: provenance (`file_name`, `file_path`, `source_file`, `canon_status`, chunk indices, `source_type`). |
| `score` / `distance` | Similarity / rank signals from vector search. |

### 4.3 Server-side domain (417-vault — declarative)

| Concept | Typical implementation |
|---------|-------------------------|
| **Document / chunk** | Stored in Chroma (and derived from markdown lore). |
| **Embedding** | Vector from sentence-transformers model (dimension aligned with collection, e.g. 384 for `all-MiniLM-L6-v2`). |
| **Collection** | Chroma collection backing `/api/search` and context for `/api/query`. |
| **RAG answer** | LLM completion over retrieved context via **Grok** (`GROK_API_KEY`, `GROK_MODEL`, `GROK_API_URL`). |
| **Indexer job** | `indexer.py` + `LORE_FOLDER` — batch or scheduled; not triggered by iOS app in current design. |

---

## 5. Client application architecture (this repo)

### 5.1 Composition root

`Project_417_VaultApp` injects:

- `APIClient`
- `SessionManager`
- `OnDeviceVaultStore`

into `ContentView` → `SearchView`.

### 5.2 Query execution path

```mermaid
sequenceDiagram
    participant UI as SearchView
    participant SM as SessionManager
    participant ODV as OnDeviceVaultStore
    participant API as APIClient

    UI->>SM: recordQuery(text)
    alt On-device mode
        UI->>ODV: search / extractiveAsk
        ODV-->>UI: VaultSearchResponse / VaultQueryResponse
    else Remote API
        UI->>API: search / ragQuery
        API-->>UI: decoded DTOs
    end
```

### 5.3 Platform targets

| Platform | Notes |
|----------|--------|
| **iOS / iPadOS** | `NavigationSplitView` with `preferredCompactColumn` for phone; Settings sheet; markdown import via parent-level `fileImporter` after sheet dismiss; `NSLocalNetworkUsageDescription` + ATS merge plist for LAN HTTP. |
| **macOS** | Native Settings scene; `NSOpenPanel` for folder import; no iOS sheet/fileImporter issues. |
| **visionOS** | Included in `SUPPORTED_PLATFORMS`; shares non-macOS navigation paths where compiled. |

---

## 6. Backend architecture (417-vault — reference)

| Component | Role |
|-----------|------|
| **Entry** | `uvicorn main:app` (e.g. `--port 8001` in your local setup). |
| **Config** | `.env` + `python-dotenv` (not pydantic-settings in your summary). |
| **Vector store** | ChromaDB at `CHROMA_DB_PATH` (default `./chroma_db`). |
| **Embeddings** | In-process sentence-transformers (`all-MiniLM-L6-v2`). |
| **LLM** | Grok/xAI HTTP API (`https://api.x.ai/v1/chat/completions`). |
| **CORS** | `CORS_ORIGINS` for browser clients; irrelevant to native `URLSession`. |
| **Packaging** | `Dockerfile`, `fly.toml`, `DEPLOY.md` for Fly.io + volume for persistence. |

**Resource implication:** Local embedding models increase **RAM/CPU** requirements on the host relative to “API-only embeddings.”

---

## 7. Security & trust boundaries

| Boundary | Current state | Hardening direction |
|----------|---------------|---------------------|
| **Client → API** | No auth headers in `APIClient`. | `Authorization: Bearer` or `X-API-Key` + Keychain. |
| **Secrets** | Grok key only on server (`fly secrets`). | Never ship LLM keys in the app. |
| **TLS** | Production should use **HTTPS**; LAN dev may use HTTP with ATS exceptions on iOS. | Pin or trust system CAs; avoid cleartext on public internet. |
| **Local markdown import** | Security-scoped URLs, copy to sandbox. | Standard iOS document-picker contract. |

---

## 8. Data flow summary

1. **Production RAG:** Lore on disk (`LORE_FOLDER`) → **indexer** → **Chroma** → **API** serves **search** and **query** → **Swift client** renders chunks and answers.
2. **Session memory:** Queries appended per session on device only; export/import JSON for portability between installs.
3. **Optional offline path:** User imports `.md` into app sandbox → **OnDeviceVaultStore** chunks and scores locally → same UI without server (not equivalent to Grok RAG).

---

## 9. Versioning & drift

- **Client DTOs** in `APIClient.swift` should stay aligned with FastAPI `response_model` / OpenAPI.
- **Session archive** uses explicit `version` for forward-compatible import.
- **Backend** model names and env vars (`GROK_*`, `CHROMA_DB_PATH`, `LORE_FOLDER`) are the **source of truth** for server behavior; update this document when those change.

---

*Generated for the Project 417 Vault workspace. Backend details reflect your stated 417-vault configuration; adjust sections 6–7 if the other repo diverges.*
