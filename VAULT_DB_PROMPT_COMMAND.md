# Vault Database Design Prompt Command

Copy and paste this entire block into your other project:

```markdown
## Goal

Design a database (and optionally an API layer) for a "Vault" desktop application that will be used as a proof-of-concept for a medium-sized firm. The Vault is a RAG (retrieval-augmented generation) knowledge base: it stores text chunks with vector embeddings, supports semantic search, and can optionally send retrieved context to an LLM for answers. The desktop app must be able to "swap" one database/backend in for another without changing the app; so the contract below is the fixed interface.

## Required API contract (HTTP)

The Vault client (desktop app) calls these endpoints. Any backend you design must expose them as specified.

### 1. Health check
- **GET** `/health`
- **Response:** `{"status": "healthy"}` (or equivalent so clients can confirm the server is up).

### 2. Search (retrieve chunks only; no LLM)
- **GET** `/api/search?query=<url-encoded query>&top_k=<integer>`
- **Response:** JSON object with:
  - `chunks`: array of chunk objects (see Chunk shape below).
  - `count`: integer, number of chunks returned (e.g. `len(chunks)`).

### 3. RAG query (retrieve chunks + LLM answer; optional for "search-only" demos)
- **POST** `/api/query`
- **Body:** `{"query": "<string>", "top_k": <optional integer>}`
- **Response:** JSON object with:
  - `response`: string (LLM answer).
  - `sources`: array of strings (e.g. file paths or source identifiers).
  - `chunks_used`: integer.
  - Optional: `raw_chunks`, `token_usage`, `cost`.

### 4. Stats (optional but useful for demos)
- **GET** `/api/stats`
- **Response:** e.g. `{"total_chunks": N, "lore_chunks": N1, "grok_chunks": N2, "collection_name": "..."}` or similar.

## Chunk shape (search response)

Each element of `chunks` in the search response must be a JSON object that includes at least:

- **id** (string): unique chunk identifier.
- **content** (string): the chunk text.
- **metadata** (object): at least:
  - **file_path** or **source_file** (string): path or identifier of the source document.
  - **file_name** (string): display name of the file/source.
  - **canon_status** (string): e.g. `"active"`, `"archived"`, or `"reference"` (for prioritization in UI).
- **score** or **distance** (number): relevance score or distance (e.g. similarity score or L2 distance). If you use distance, the client may treat lower as better; if score, higher as better.

Additional metadata fields (e.g. `chunk_index`, `total_chunks`, `source_type`, `file_hash`) are optional but useful for debugging and for compatibility with the existing Vault backend.

## Database / storage requirements

The Vault currently uses a vector store (e.g. Chroma-style) with:

1. **Per chunk:**
   - A unique **id**.
   - **Text content** (chunk).
   - **Dense vector embedding** (fixed dimension, e.g. 384 for `all-MiniLM-L6-v2`). Used for similarity search.
   - **Metadata** (flat or nested key-value) that can be stored and returned as in the Chunk shape above.

2. **Operations the backend must support:**
   - **Similarity search:** given a query string, embed it with the same model, then return the top-k chunks by similarity (e.g. cosine or L2).
   - **Optional:** add/update/delete chunks by id; list chunks by metadata (e.g. by file_path) for re-indexing or "swap DB" workflows.

3. **Embedding model:** If the Vault backend is to remain "swap-friendly," the embedding dimension and (if possible) the model name should be configurable. Current reference: `all-MiniLM-L6-v2` (384 dimensions). Document the dimension and model in your design so the Vault can be pointed at the same or a compatible model.

## Deliverables to produce

1. **Database schema or storage design:** Tables/collections and fields (including vector column if SQL), or equivalent for your chosen store (e.g. document store, vector DB). Include the exact chunk/metadata schema that matches the Chunk shape above.
2. **API mapping:** For each endpoint above, state how your DB is queried (e.g. "search is implemented as: embed query, then vector similarity search, then return chunks in the required JSON shape").
3. **Swap-in instructions:** How to "point" the Vault backend at this database (e.g. connection string, env vars, or a thin adapter interface). If you produce a separate service, describe how the Vault backend would call it (same HTTP contract above vs. internal API).
4. **Optional:** Sample `.env` or config snippet for the Vault backend to use this DB (e.g. `DATABASE_URL`, `EMBEDDING_MODEL`, `VECTOR_DIM`).
```