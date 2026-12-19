# Central RAG settings. Change them in .env, not in the code,
# so that every eval run documents which settings it used.
Rails.application.configure do
  config.x.rag.chunk_strategy = ENV.fetch("RAG_CHUNK_STRATEGY", "paragraph")
  config.x.rag.top_k = ENV.fetch("RAG_TOP_K", 5).to_i
  config.x.rag.search_mode = ENV.fetch("RAG_SEARCH", "vector") # vector | hybrid
  config.x.rag.rerank = ENV["RAG_RERANK"] == "1"                 # LLM re-sorts the candidates
  config.x.rag.rerank_candidates = ENV.fetch("RAG_RERANK_CANDIDATES", 30).to_i
  config.x.rag.embedding_model = ENV.fetch("EMBEDDING_MODEL", "text-embedding-3-small")
  config.x.rag.embedding_dimensions = 1536 # must match the vector column in the migration
end
