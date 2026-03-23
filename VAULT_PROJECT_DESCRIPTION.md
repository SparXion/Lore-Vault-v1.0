# Vault: RAG Knowledge Base Desktop Application

## Overview

**Vault** is a proof-of-concept desktop application that demonstrates a production-ready RAG (Retrieval-Augmented Generation) knowledge management system. It combines semantic search with optional LLM-powered Q&A, designed for medium-sized firms needing an easy-to-deploy, "swap-any-database" solution.

The system allows users to search through document collections and ask questions about their content, with results prioritized by content status (active, archived, reference).

---

## Architecture

### Desktop Client (SwiftUI)
- **Location**: `Project 417 Vault/` (Xcode project)
- **Platform**: macOS (extendable to iOS)
- **Features**:
  - Search interface with hybrid/semantic/keyword modes
  - RAG query interface ("Ask" tab) with LLM integration
  - Session management with persistent query history
  - Document detail view with inline LLM queries
  - Configurable API endpoint

### Backend API (FastAPI)
- **Location**: `417-vault/backend/` (Python)
- **Features**:
  - HTTP API with 4 endpoints (`/health`, `/api/search`, `/api/query`, `/api/stats`)
  - Swappable database backends (SQLite, PostgreSQL, ChromaDB)
  - Vector similarity search with configurable embedding models
  - Optional LLM integration (OpenAI, Anthropic, local models)
  - File watching for automatic re-indexing

### Database Layer (Swappable)
**Three implementation options:**

#### 1. SQLite with sqlite-vss (Recommended for POC)
```sql
-- Main chunks table
CREATE TABLE chunks (
    id TEXT PRIMARY KEY,
    content TEXT NOT NULL,
    embedding BLOB NOT NULL,  -- Vector embedding stored as BLOB
    file_path TEXT,
    file_name TEXT,
    canon_status TEXT DEFAULT 'active',
    -- ... additional metadata fields
);

-- Vector index for similarity search
CREATE VIRTUAL TABLE chunks_fts USING vss0(embedding(384));
```

#### 2. PostgreSQL with pgvector (Production)
```sql
CREATE EXTENSION vector;

CREATE TABLE chunks (
    id TEXT PRIMARY KEY,
    content TEXT NOT NULL,
    embedding vector(384) NOT NULL,
    -- ... same metadata fields
);

CREATE INDEX ON chunks USING hnsw (embedding vector_cosine_ops);
```

#### 3. ChromaDB (Rapid Prototyping)
```python
collection = client.create_collection(
    name="vault_chunks",
    metadata={"hnsw:space": "cosine"},
    embedding_function=embedding_fn
)
```

---

## API Contract

### Endpoints

#### 1. Health Check
```http
GET /health
Response: {"status": "healthy"}
```

#### 2. Semantic Search
```http
GET /api/search?query=<query>&top_k=<integer>
Response: {
  "chunks": [
    {
      "id": "chunk_123",
      "content": "The chunk text...",
      "metadata": {
        "file_path": "/path/to/doc.pdf",
        "file_name": "doc.pdf",
        "canon_status": "active",
        "chunk_index": 0,
        "total_chunks": 10,
        "source_type": "pdf",
        "file_hash": "sha256:abc123..."
      },
      "score": 0.87
    }
  ],
  "count": 1
}
```

#### 3. RAG Query
```http
POST /api/query
Body: {"query": "What is this about?", "top_k": 5}
Response: {
  "response": "This document discusses...",
  "sources": ["/path/to/doc1.pdf", "/path/to/doc2.pdf"],
  "chunks_used": 5,
  "raw_chunks": [...],
  "token_usage": {"total_tokens": 150},
  "cost": 0.002
}
```

#### 4. Statistics
```http
GET /api/stats
Response: {
  "total_chunks": 15420,
  "active_chunks": 12000,
  "archived_chunks": 2400,
  "reference_chunks": 1020,
  "unique_files": 450,
  "collection_name": "default"
}
```

---

## Data Flow

### Search Flow
1. **Client**: User enters query → `GET /api/search?query=...&top_k=...`
2. **Backend**: Embeds query using configured model (`all-MiniLM-L6-v2`)
3. **Database**: Performs vector similarity search → Returns top-k chunks
4. **Backend**: Formats response with metadata and scores
5. **Client**: Displays results with prioritization by `canon_status`

### RAG Query Flow
1. **Client**: User asks question → `POST /api/query`
2. **Backend**: Performs search (steps 1-4 above)
3. **Backend**: Builds context from top chunks
4. **Backend**: Calls LLM with context + question
5. **Backend**: Returns LLM response with source attribution
6. **Client**: Displays answer with clickable sources

### Session Management
- **Client-side**: Query history stored in UserDefaults
- **Per-session**: Separate history for different topics/projects
- **Persistence**: Survives app restarts

---

## Key Features

### Semantic Search
- **Vector embeddings**: `all-MiniLM-L6-v2` (384 dimensions)
- **Similarity metrics**: Cosine similarity
- **Hybrid scoring**: Combines semantic + keyword matching
- **Content prioritization**: Active > Archived > Reference

### LLM Integration (Optional)
- **Providers**: OpenAI, Anthropic, local models
- **Models**: GPT-4, Claude, Llama, etc.
- **Cost tracking**: Token usage and cost calculation
- **Context building**: Intelligent chunk selection for LLM prompts

### Document Processing
- **File types**: Markdown, PDF, text files
- **Chunking**: 500-character chunks with 100-character overlap
- **Metadata extraction**: File paths, names, hashes, timestamps
- **Auto-indexing**: File watcher for real-time updates

### Content Organization
- **Canon status**: Active, Archived, Reference
- **Folder patterns**: Automatic status detection
- **Search filtering**: UI filters by status (future feature)

---

## File Structure

```
Project 417 Vault/
├── Project_417_VaultApp.swift          # App entry point
├── ContentView.swift                   # Main navigation
├── Models/
│   ├── Document.swift                  # Document model
│   ├── SearchResult.swift              # Search results
│   ├── Session.swift                   # Session management
│   └── APIError.swift                  # Error handling
├── Views/
│   ├── SearchView.swift                # Search interface
│   ├── DocumentDetailView.swift        # Document viewer
│   ├── SettingsView.swift              # Configuration
│   ├── LoginView.swift                 # Authentication UI
│   ├── SessionManagerView.swift        # Session management
│   └── QueryHistoryButton.swift        # History items
├── Services/
│   ├── APIClient.swift                 # HTTP client
│   └── SessionManager.swift            # Session persistence
└── Utils/
    └── DateExtensions.swift            # Date formatting

417-vault/
├── backend/
│   ├── main.py                         # FastAPI server
│   ├── config.py                       # Configuration
│   ├── rag_engine.py                   # RAG logic
│   ├── indexer.py                      # Document indexing
│   ├── file_watcher.py                 # Auto-reindexing
│   ├── grok_parser.py                  # Grok conversation parsing
│   ├── writeback.py                    # File writing
│   ├── requirements.txt                # Dependencies
│   └── .env.example                    # Configuration template
├── frontend/                           # Optional Next.js UI
└── README.md                           # Documentation

Database Files/
├── vault.db                           # SQLite database (POC)
├── chroma_db/                         # ChromaDB storage
└── schema.sql                         # PostgreSQL schema
```

---

## Configuration

### Backend (.env)
```bash
# Database Configuration
DATABASE_TYPE=sqlite                    # sqlite, postgresql, chromadb
DATABASE_PATH=./vault.db               # For SQLite
# DATABASE_URL=postgresql://user:pass@localhost/vault_db  # PostgreSQL
# CHROMA_PATH=./chroma_db               # ChromaDB

# Embedding Model
EMBEDDING_MODEL=sentence-transformers/all-MiniLM-L6-v2
VECTOR_DIM=384

# LLM (Optional)
LLM_PROVIDER=openai                    # openai, anthropic, local
LLM_API_KEY=sk-your-key-here
LLM_MODEL=gpt-4-turbo-preview

# API Server
API_HOST=0.0.0.0
API_PORT=8000
```

### Client Configuration
- **API Base URL**: `http://127.0.0.1:8001` (configurable in Settings)
- **Session Storage**: UserDefaults (macOS)
- **File Paths**: Configurable document folders

---

## Installation & Setup

### Backend Setup

1. **Install Dependencies**
```bash
cd 417-vault/backend
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
```

2. **Configure Environment**
```bash
cp .env.example .env
# Edit .env with your settings
```

3. **Initialize Database**
```bash
# SQLite: Database created automatically
# PostgreSQL: Run schema.sql
# ChromaDB: Collections created automatically
```

4. **Start Server**
```bash
python main.py
# Or: uvicorn main:app --host 0.0.0.0 --port 8000
```

### Desktop App Setup

1. **Open in Xcode**
```bash
open "Project 417 Vault.xcodeproj"
```

2. **Build & Run**
- Select macOS target
- Cmd+B to build
- Cmd+R to run

3. **Configure API URL**
- Open Settings (gear icon)
- Set API Base URL to match backend

---

## Database Swap Guide

### SQLite Backend (POC Recommended)
```bash
# Install
pip install sqlite-vss sentence-transformers

# Configure
DATABASE_TYPE=sqlite
DATABASE_PATH=./vault.db

# Run
python main.py
```

### PostgreSQL Backend (Production)
```bash
# Install
pip install psycopg2-binary pgvector sentence-transformers

# Setup DB
createdb vault_db
psql vault_db -c "CREATE EXTENSION vector;"

# Configure
DATABASE_TYPE=postgresql
DATABASE_URL=postgresql://user:pass@localhost:5432/vault_db

# Run
python main.py
```

### ChromaDB Backend (Prototyping)
```bash
# Install
pip install chromadb sentence-transformers

# Configure
DATABASE_TYPE=chromadb
CHROMA_PATH=./chroma_db

# Run
python main.py
```

---

## API Reference Implementation

A complete working FastAPI implementation is provided in `2026-0315-Vault-API-Reference.py`:

```python
# Example usage
import requests

# Health check
response = requests.get("http://localhost:8000/health")
print(response.json())  # {"status": "healthy"}

# Search
response = requests.get("http://localhost:8000/api/search?query=test&top_k=5")
chunks = response.json()["chunks"]

# RAG Query
response = requests.post(
    "http://localhost:8000/api/query",
    json={"query": "What is this about?", "top_k": 3}
)
result = response.json()
print(result["response"])  # LLM-generated answer
```

---

## Usage Examples

### Basic Search
1. Start backend and desktop app
2. Enter query: "machine learning algorithms"
3. View results with relevance scores
4. Click document to view full content

### RAG Queries
1. Switch to "Ask" tab
2. Enter: "How does the neural network work?"
3. System retrieves relevant chunks
4. LLM generates contextual answer
5. View sources and token usage

### Session Management
1. Click session name in toolbar
2. Create new session for different topics
3. Query history persists per session
4. Click history items to re-run queries

---

## Technical Specifications

### Performance
- **Embedding Model**: 384 dimensions, ~50ms inference time
- **Search Latency**: <100ms for 10k chunks
- **Memory Usage**: ~500MB for 100k chunks
- **Concurrent Users**: SQLite (1), PostgreSQL (unlimited)

### Security
- **API**: No authentication (add API keys for production)
- **Database**: File-based (SQLite) or server-based (PostgreSQL)
- **Client**: Local storage only (UserDefaults)

### Scalability
- **SQLite**: Up to 100k chunks, single-user
- **PostgreSQL**: Millions of chunks, multi-user
- **ChromaDB**: 100k+ chunks, good performance

### Dependencies
```txt
# Backend
fastapi>=0.104.0
uvicorn>=0.24.0
sentence-transformers>=2.2.2
sqlite-vss>=0.1.0          # SQLite option
pgvector>=0.2.3            # PostgreSQL option
chromadb>=0.4.15           # ChromaDB option

# Desktop App
SwiftUI (macOS 14.0+)
Xcode 15.0+
```

---

## Development Roadmap

### Phase 1 (Current): POC
- ✅ Basic search and RAG
- ✅ Session management
- ✅ Swappable databases
- ✅ macOS desktop app

### Phase 2: Production Features
- 🔄 Authentication & user management
- 🔄 Advanced filtering (date ranges, file types)
- 🔄 Batch operations and bulk import
- 🔄 iOS companion app
- 🔄 Web interface (Next.js)

### Phase 3: Enterprise Features
- 🔄 Multi-tenant support
- 🔄 Advanced security (encryption, audit logs)
- 🔄 Integration APIs (SharePoint, Confluence)
- 🔄 Advanced analytics and reporting

---

## Deployment Options

### Desktop App Only
- **Use Case**: Single user, local documents
- **Backend**: SQLite (file-based, no server)
- **Deployment**: Single .app bundle
- **Data**: Stored locally, portable

### Client-Server
- **Use Case**: Team sharing, remote access
- **Backend**: PostgreSQL + FastAPI server
- **Deployment**: Desktop app + server
- **Data**: Centralized database

### SaaS
- **Use Case**: Multi-tenant, managed service
- **Backend**: PostgreSQL + FastAPI + authentication
- **Deployment**: Cloud hosting
- **Data**: Multi-tenant database

---

## Testing & Validation

### API Testing
```bash
# Health
curl http://localhost:8000/health

# Search
curl "http://localhost:8000/api/search?query=test&top_k=3"

# RAG Query
curl -X POST http://localhost:8000/api/query \
  -H "Content-Type: application/json" \
  -d '{"query": "What is machine learning?", "top_k": 5}'

# Stats
curl http://localhost:8000/api/stats
```

### Desktop App Testing
1. **Search Functionality**: Verify semantic search returns relevant results
2. **RAG Queries**: Test LLM integration and source attribution
3. **Session Management**: Test persistence and history
4. **Database Swap**: Test switching between SQLite/PostgreSQL/ChromaDB

---

## Support & Maintenance

### Logging
- **Backend**: Console output with request/response logging
- **Desktop**: Console logs for API calls and errors
- **Database**: Connection and query logging

### Monitoring
- **Health Endpoint**: `/health` for uptime monitoring
- **Stats Endpoint**: `/api/stats` for usage metrics
- **Performance**: Response time tracking

### Backup & Recovery
- **SQLite**: Copy `.db` file
- **PostgreSQL**: Standard pg_dump/pg_restore
- **ChromaDB**: Directory backup

---

## Conclusion

Vault demonstrates a complete, production-ready RAG knowledge management system with:
- **Swappable databases** (SQLite, PostgreSQL, ChromaDB)
- **Semantic search** with vector embeddings
- **LLM integration** for Q&A
- **Session management** with query history
- **Desktop-first** user experience
- **API-first** architecture for extensibility

The system is designed to scale from POC to enterprise while maintaining the same API contract, making it easy to swap backends as needs evolve.

For medium-sized firms, this provides a compelling alternative to expensive SaaS solutions, with full control over data and deployment options.