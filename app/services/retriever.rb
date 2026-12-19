# Finds the chunks most similar to a question (vector search via pgvector).
#
# Week-3 ideas: hybrid search (Postgres full-text + vectors with
# Reciprocal Rank Fusion), a reranker, query rewriting.
# Measure every change with `bin/rails eval:retrieval`.
class Retriever
  Result = Struct.new(:chunk, :distance, keyword_init: true)

  def initialize(embedder: Embedder.new, strategy: Rails.configuration.x.rag.chunk_strategy)
    @embedder = embedder
    @strategy = strategy
  end

  def call(question, k: Rails.configuration.x.rag.top_k)
    vector = @embedder.embed_one(question)

    Chunk.with_strategy(@strategy)
         .nearest_neighbors(:embedding, vector, distance: "cosine")
         .first(k)
         .map { |chunk| Result.new(chunk: chunk, distance: chunk.neighbor_distance) }
  end
end
