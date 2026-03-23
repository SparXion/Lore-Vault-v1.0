"""
Vault API Reference Implementation

This is a minimal reference implementation of the Vault API contract using:
- FastAPI for the HTTP server
- SQLite with sqlite-vss for vector storage
- sentence-transformers for embeddings

To run:
    pip install fastapi uvicorn sqlite-vss sentence-transformers
    python 2026-0315-Vault-API-Reference.py

Then test with:
    curl http://localhost:8000/health
    curl "http://localhost:8000/api/search?query=test&top_k=5"
"""

import os
import sqlite3
import json
from typing import Optional, List, Dict, Any
from datetime import datetime

from fastapi import FastAPI, HTTPException, Query
from pydantic import BaseModel
from sentence_transformers import SentenceTransformer
from sqlite_vss import vss0

# Configuration (normally from env vars)
EMBEDDING_MODEL = os.getenv("EMBEDDING_MODEL", "sentence-transformers/all-MiniLM-L6-v2")
VECTOR_DIM = int(os.getenv("VECTOR_DIM", "384"))
DATABASE_PATH = os.getenv("DATABASE_PATH", "vault.db")
LLM_PROVIDER = os.getenv("LLM_PROVIDER", "openai")  # For RAG queries
LLM_API_KEY = os.getenv("LLM_API_KEY", "")
LLM_MODEL = os.getenv("LLM_MODEL", "gpt-4-turbo-preview")

app = FastAPI(title="Vault API", version="1.0.0")

# Initialize embedding model
print(f"Loading embedding model: {EMBEDDING_MODEL}")
embedding_model = SentenceTransformer(EMBEDDING_MODEL)

# Initialize database
def init_database():
    """Initialize SQLite database with vector extension"""
    conn = sqlite3.connect(DATABASE_PATH)
    conn.enable_load_extension(True)
    vss0.load(conn)
    
    # Create schema if not exists
    conn.execute("""
        CREATE TABLE IF NOT EXISTS chunks (
            id TEXT PRIMARY KEY,
            content TEXT NOT NULL,
            embedding BLOB NOT NULL,
            file_path TEXT,
            file_name TEXT,
            canon_status TEXT DEFAULT 'active',
            chunk_index INTEGER,
            total_chunks INTEGER,
            source_type TEXT,
            file_hash TEXT,
            created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
        )
    """)
    
    # Create vector index (sqlite-vss uses a virtual table)
    # Note: In production, you'd create this properly with vss0
    conn.execute("""
        CREATE INDEX IF NOT EXISTS idx_chunks_file_path ON chunks(file_path)
    """)
    conn.execute("""
        CREATE INDEX IF NOT EXISTS idx_chunks_canon_status ON chunks(canon_status)
    """)
    
    conn.commit()
    conn.close()
    print(f"Database initialized: {DATABASE_PATH}")

init_database()

def get_db():
    """Get database connection"""
    conn = sqlite3.connect(DATABASE_PATH)
    conn.enable_load_extension(True)
    vss0.load(conn)
    conn.row_factory = sqlite3.Row
    return conn

def embed_text(text: str) -> bytes:
    """Convert text to embedding vector"""
    embedding = embedding_model.encode(text)
    return embedding.tobytes()

def cosine_similarity(vec1: bytes, vec2: bytes) -> float:
    """Calculate cosine similarity between two vectors"""
    import numpy as np
    v1 = np.frombuffer(vec1, dtype=np.float32)
    v2 = np.frombuffer(vec2, dtype=np.float32)
    dot_product = np.dot(v1, v2)
    norm1 = np.linalg.norm(v1)
    norm2 = np.linalg.norm(v2)
    return dot_product / (norm1 * norm2)

# Pydantic models for request/response
class QueryRequest(BaseModel):
    query: str
    top_k: Optional[int] = 5

class ChunkMetadata(BaseModel):
    file_path: Optional[str] = None
    file_name: Optional[str] = None
    canon_status: Optional[str] = "active"
    chunk_index: Optional[int] = None
    total_chunks: Optional[int] = None
    source_type: Optional[str] = None
    file_hash: Optional[str] = None

class Chunk(BaseModel):
    id: str
    content: str
    metadata: ChunkMetadata
    score: Optional[float] = None
    distance: Optional[float] = None

class SearchResponse(BaseModel):
    chunks: List[Chunk]
    count: int

class QueryResponse(BaseModel):
    response: str
    sources: List[str]
    chunks_used: int
    raw_chunks: Optional[List[Chunk]] = None
    token_usage: Optional[Dict[str, Any]] = None
    cost: Optional[float] = None

class StatsResponse(BaseModel):
    total_chunks: int
    active_chunks: int
    archived_chunks: int
    reference_chunks: int
    unique_files: int
    collection_name: str = "default"

# API Endpoints

@app.get("/health")
async def health_check():
    """Health check endpoint"""
    try:
        db = get_db()
        db.execute("SELECT 1")
        db.close()
        return {"status": "healthy"}
    except Exception as e:
        raise HTTPException(status_code=503, detail=f"Unhealthy: {str(e)}")

@app.get("/api/search", response_model=SearchResponse)
async def search(
    query: str = Query(..., description="Search query string"),
    top_k: int = Query(10, ge=1, le=100, description="Number of results to return")
):
    """
    Search for chunks by semantic similarity.
    
    Returns top-k chunks matching the query, ordered by relevance score.
    """
    db = get_db()
    try:
        # Embed query
        query_embedding = embed_text(query)
        
        # For SQLite without proper vss0 setup, we'll do a simple linear search
        # In production, use proper vector index
        all_chunks = db.execute("""
            SELECT id, content, embedding, file_path, file_name, canon_status,
                   chunk_index, total_chunks, source_type, file_hash
            FROM chunks
        """).fetchall()
        
        # Calculate similarities
        results = []
        for row in all_chunks:
            similarity = cosine_similarity(query_embedding, row["embedding"])
            results.append({
                "row": row,
                "score": similarity
            })
        
        # Sort by score (descending) and take top_k
        results.sort(key=lambda x: x["score"], reverse=True)
        results = results[:top_k]
        
        # Format response
        chunks = []
        for result in results:
            row = result["row"]
            chunks.append(Chunk(
                id=row["id"],
                content=row["content"],
                metadata=ChunkMetadata(
                    file_path=row["file_path"],
                    file_name=row["file_name"],
                    canon_status=row["canon_status"],
                    chunk_index=row["chunk_index"],
                    total_chunks=row["total_chunks"],
                    source_type=row["source_type"],
                    file_hash=row["file_hash"]
                ),
                score=result["score"]
            ))
        
        return SearchResponse(chunks=chunks, count=len(chunks))
    
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Search failed: {str(e)}")
    finally:
        db.close()

@app.post("/api/query", response_model=QueryResponse)
async def rag_query(request: QueryRequest):
    """
    RAG query: retrieve chunks and generate LLM answer.
    
    This endpoint performs semantic search and then sends the results
    to an LLM to generate an answer based on the retrieved context.
    """
    # First, perform search
    search_response = await search(query=request.query, top_k=request.top_k or 5)
    chunks = search_response.chunks
    
    if not chunks:
        return QueryResponse(
            response="No relevant chunks found.",
            sources=[],
            chunks_used=0
        )
    
    # Build context from chunks
    context = "\n\n".join([f"[{i+1}] {chunk.content}" for i, chunk in enumerate(chunks)])
    
    # Call LLM (simplified - in production, use proper LLM client)
    llm_response = "This is a placeholder LLM response. Configure LLM_PROVIDER and LLM_API_KEY to enable."
    
    if LLM_PROVIDER == "openai" and LLM_API_KEY:
        try:
            import openai
            openai.api_key = LLM_API_KEY
            response = openai.ChatCompletion.create(
                model=LLM_MODEL,
                messages=[
                    {"role": "system", "content": "Answer the question based on the provided context. Cite sources when possible."},
                    {"role": "user", "content": f"Context:\n{context}\n\nQuestion: {request.query}"}
                ]
            )
            llm_response = response.choices[0].message.content
            token_usage = response.usage.dict() if hasattr(response, 'usage') else None
        except Exception as e:
            llm_response = f"LLM error: {str(e)}"
            token_usage = None
    else:
        token_usage = None
    
    # Extract unique sources
    sources = list(set([
        chunk.metadata.file_path 
        for chunk in chunks 
        if chunk.metadata.file_path
    ]))
    
    return QueryResponse(
        response=llm_response,
        sources=sources,
        chunks_used=len(chunks),
        raw_chunks=chunks,
        token_usage=token_usage
    )

@app.get("/api/stats", response_model=StatsResponse)
async def get_stats():
    """Get database statistics"""
    db = get_db()
    try:
        stats = db.execute("""
            SELECT 
                COUNT(*) as total_chunks,
                COUNT(CASE WHEN canon_status = 'active' THEN 1 END) as active_chunks,
                COUNT(CASE WHEN canon_status = 'archived' THEN 1 END) as archived_chunks,
                COUNT(CASE WHEN canon_status = 'reference' THEN 1 END) as reference_chunks,
                COUNT(DISTINCT file_path) as unique_files
            FROM chunks
        """).fetchone()
        
        return StatsResponse(
            total_chunks=stats["total_chunks"],
            active_chunks=stats["active_chunks"],
            archived_chunks=stats["archived_chunks"],
            reference_chunks=stats["reference_chunks"],
            unique_files=stats["unique_files"],
            collection_name=os.getenv("VAULT_COLLECTION_NAME", "default")
        )
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Stats failed: {str(e)}")
    finally:
        db.close()

# Helper endpoint to add sample data (for testing)
@app.post("/api/chunks")
async def add_chunk(chunk: Chunk):
    """Add a chunk to the database (for testing/demo purposes)"""
    db = get_db()
    try:
        # Embed content
        embedding = embed_text(chunk.content)
        
        db.execute("""
            INSERT OR REPLACE INTO chunks 
            (id, content, embedding, file_path, file_name, canon_status,
             chunk_index, total_chunks, source_type, file_hash, updated_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """, (
            chunk.id,
            chunk.content,
            embedding,
            chunk.metadata.file_path,
            chunk.metadata.file_name,
            chunk.metadata.canon_status,
            chunk.metadata.chunk_index,
            chunk.metadata.total_chunks,
            chunk.metadata.source_type,
            chunk.metadata.file_hash,
            datetime.now()
        ))
        db.commit()
        return {"status": "success", "id": chunk.id}
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Failed to add chunk: {str(e)}")
    finally:
        db.close()

if __name__ == "__main__":
    import uvicorn
    print("\n" + "="*50)
    print("Vault API Server")
    print("="*50)
    print(f"Embedding Model: {EMBEDDING_MODEL}")
    print(f"Vector Dimension: {VECTOR_DIM}")
    print(f"Database: {DATABASE_PATH}")
    print(f"LLM Provider: {LLM_PROVIDER}")
    print("\nStarting server on http://localhost:8000")
    print("API docs available at http://localhost:8000/docs")
    print("="*50 + "\n")
    
    uvicorn.run(app, host="0.0.0.0", port=8000)
