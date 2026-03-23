# Vault Backend Swap-in Guide

This guide explains how to swap different database backends for the Vault desktop application without changing the client code.

## Quick Start

### 1. Choose Your Backend

**For POC/Development:**
- **SQLite with sqlite-vss** (recommended) - No server, single file, easy to share

**For Production:**
- **PostgreSQL with pgvector** - Robust, concurrent access, scalable

**For Rapid Prototyping:**
- **ChromaDB** - Minimal setup, automatic embedding management

### 2. Install Dependencies

```bash
# For SQLite backend
pip install fastapi uvicorn sqlite-vss sentence-transformers

# For PostgreSQL backend
pip install fastapi uvicorn psycopg2-binary pgvector sentence-transformers

# For ChromaDB backend
pip install fastapi uvicorn chromadb sentence-transformers
```

### 3. Configure Environment

Copy `2026-0315-vault.env.example` to `.env` and set:

```bash
# For SQLite
DATABASE_TYPE=sqlite
DATABASE_PATH=./vault.db

# For PostgreSQL
DATABASE_TYPE=postgresql
DATABASE_URL=postgresql://user:pass@localhost:5432/vault_db

# For ChromaDB
DATABASE_TYPE=chromadb
CHROMA_PATH=./chroma_db
```

### 4. Initialize Database

**SQLite:**
```python
# Database is created automatically on first run
python 2026-0315-Vault-API-Reference.py
```

**PostgreSQL:**
```bash
# Create database and extension
createdb vault_db
psql vault_db -c "CREATE EXTENSION vector;"

# Run schema creation (see design doc)
psql vault_db -f schema.sql
```

**ChromaDB:**
```python
# Collection created automatically on first use
# No manual initialization needed
```

### 5. Start API Server

```bash
python 2026-0315-Vault-API-Reference.py
# Or with uvicorn directly:
uvicorn main:app --host 0.0.0.0 --port 8000
```

### 6. Point Vault Desktop App

The Vault desktop app should be configured to connect to:
```
http://localhost:8000
```

All backends expose the same API contract, so no client changes are needed.

## API Contract Verification

Test that your backend implements the contract correctly:

```bash
# Health check
curl http://localhost:8000/health
# Expected: {"status": "healthy"}

# Search
curl "http://localhost:8000/api/search?query=test&top_k=5"
# Expected: {"chunks": [...], "count": N}

# RAG Query
curl -X POST http://localhost:8000/api/query \
  -H "Content-Type: application/json" \
  -d '{"query": "What is this about?", "top_k": 3}'
# Expected: {"response": "...", "sources": [...], "chunks_used": N}

# Stats
curl http://localhost:8000/api/stats
# Expected: {"total_chunks": N, "active_chunks": N1, ...}
```

## Backend-Specific Notes

### SQLite Backend

**Pros:**
- Zero configuration
- Single file database (easy to backup/share)
- No server process needed
- Perfect for POC and single-user scenarios

**Cons:**
- Not suitable for concurrent writes
- Limited scalability
- Vector search is slower than specialized DBs

**When to use:** POC, demos, single-user desktop apps

### PostgreSQL Backend

**Pros:**
- Production-grade reliability
- Concurrent access support
- Excellent performance with pgvector HNSW indexes
- ACID compliance
- Rich query capabilities

**Cons:**
- Requires PostgreSQL server setup
- More complex deployment
- Overkill for simple use cases

**When to use:** Production, multi-user, high-performance requirements

**Setup:**
```bash
# Install PostgreSQL and pgvector
# macOS: brew install postgresql
# Ubuntu: apt-get install postgresql postgresql-contrib

# Install pgvector extension
git clone --branch v0.5.1 https://github.com/pgvector/pgvector.git
cd pgvector
make
make install

# Create database
createdb vault_db
psql vault_db -c "CREATE EXTENSION vector;"
```

### ChromaDB Backend

**Pros:**
- Purpose-built for vector search
- Automatic embedding management
- Simple Python API
- Good performance out of the box

**Cons:**
- Less mature than PostgreSQL
- Fewer deployment options
- Limited query flexibility

**When to use:** Rapid prototyping, when you want minimal setup

## Migration Between Backends

### Export from SQLite

```python
import sqlite3
import json

conn = sqlite3.connect("vault.db")
chunks = conn.execute("SELECT * FROM chunks").fetchall()

# Export to JSON
with open("chunks_export.json", "w") as f:
    json.dump([dict(row) for row in chunks], f)
```

### Import to PostgreSQL

```python
import psycopg2
import json

conn = psycopg2.connect("postgresql://user:pass@localhost/vault_db")
cur = conn.cursor()

with open("chunks_export.json") as f:
    chunks = json.load(f)
    
for chunk in chunks:
    cur.execute("""
        INSERT INTO chunks (id, content, embedding, file_path, ...)
        VALUES (%s, %s, %s, %s, ...)
    """, (chunk["id"], chunk["content"], chunk["embedding"], ...))

conn.commit()
```

### Import to ChromaDB

```python
import chromadb
import json

client = chromadb.Client()
collection = client.get_or_create_collection("vault_chunks")

with open("chunks_export.json") as f:
    chunks = json.load(f)

# Add documents (ChromaDB handles embeddings automatically)
collection.add(
    ids=[chunk["id"] for chunk in chunks],
    documents=[chunk["content"] for chunk in chunks],
    metadatas=[{
        "file_path": chunk["file_path"],
        "file_name": chunk["file_name"],
        "canon_status": chunk["canon_status"],
        ...
    } for chunk in chunks]
)
```

## Troubleshooting

### SQLite: "sqlite-vss extension not found"

```bash
# Install sqlite-vss
pip install sqlite-vss

# Or build from source:
git clone https://github.com/asg017/sqlite-vss
cd sqlite-vss
make loadable
```

### PostgreSQL: "extension vector does not exist"

```bash
# Install pgvector extension (see PostgreSQL Backend section above)
psql vault_db -c "CREATE EXTENSION vector;"
```

### ChromaDB: "Collection not found"

ChromaDB creates collections automatically. If you see this error, check:
1. `CHROMA_PATH` is set correctly
2. Permissions on the ChromaDB directory
3. Collection name matches configuration

### Embedding Dimension Mismatch

If you get dimension errors:
1. Check `VECTOR_DIM` matches your embedding model
2. For `all-MiniLM-L6-v2`: use 384
3. For `all-mpnet-base-v2`: use 768
4. Re-index chunks if you change models

## Performance Tuning

### SQLite
- Use WAL mode: `PRAGMA journal_mode=WAL;`
- Increase cache: `PRAGMA cache_size=-64000;` (64MB)

### PostgreSQL
- Create HNSW index: `CREATE INDEX ON chunks USING hnsw (embedding vector_cosine_ops);`
- Tune `shared_buffers` and `work_mem` in postgresql.conf

### ChromaDB
- Use persistent client: `chromadb.PersistentClient(path="./chroma_db")`
- Adjust `hnsw:space` metadata for different similarity metrics

## Security Considerations

1. **API Authentication**: Add API keys or OAuth for production
2. **Database Access**: Restrict database connections (firewall, pg_hba.conf)
3. **Environment Variables**: Never commit `.env` files with secrets
4. **Input Validation**: The API validates inputs, but add rate limiting for production

## Next Steps

1. **Add Authentication**: Implement API key or JWT authentication
2. **Add Batch Operations**: Bulk insert/update endpoints
3. **Add Monitoring**: Logging, metrics, health checks
4. **Add Caching**: Cache frequent queries
5. **Add Backup**: Automated backup strategy for production
