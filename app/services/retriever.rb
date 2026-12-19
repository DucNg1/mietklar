# Finds the chunks most relevant to a question.
#
# Two modes, compared in the eval (SEARCH=vector|hybrid):
#   vector – cosine similarity via pgvector
#   hybrid – vector search + Postgres full-text search (German stemming),
#            merged with Reciprocal Rank Fusion (RRF)
#
# Optionally (rerank: true) an LLM re-sorts the top candidates first, see Reranker.
#
# Further ideas: query rewriting.
# Measure every change with `bin/rails eval:retrieval`.
class Retriever
  MODES = %w[vector hybrid].freeze

  Result = Struct.new(:chunk, :distance, keyword_init: true)

  # RRF constant from Cormack et al. (2009); damps the influence of top ranks.
  RRF_K = 60

  # Candidates per list (vector and full text) that hybrid search fuses.
  HYBRID_POOL = 30

  def initialize(embedder: Embedder.new,
                 strategy: Rails.configuration.x.rag.chunk_strategy,
                 mode: Rails.configuration.x.rag.search_mode,
                 hybrid_pool: HYBRID_POOL,
                 rerank_candidates: Rails.configuration.x.rag.rerank_candidates,
                 common_term_cutoff: 0.25,
                 rerank: Rails.configuration.x.rag.rerank,
                 reranker: nil)
    raise ArgumentError, "Unbekannter Suchmodus: #{mode}" unless MODES.include?(mode)

    @embedder = embedder
    @strategy = strategy
    @mode = mode
    @hybrid_pool = hybrid_pool
    @rerank_candidates = rerank_candidates
    @common_term_cutoff = common_term_cutoff
    @reranker = reranker || (Reranker.new if rerank)
  end

  def call(question, k: Rails.configuration.x.rag.top_k)
    vector = @embedder.embed_one(question)
    limit = @reranker ? [ @rerank_candidates, k ].max : k
    results = @mode == "vector" ? vector_search(vector, limit) : hybrid_search(question, vector, limit)
    @reranker ? @reranker.call(question, results, k: k) : results
  end

  # Merges several rankings (arrays of ids, best first) into one.
  # Each list contributes 1 / (RRF_K + rank) per id.
  def self.fuse(rankings, rrf_k: RRF_K)
    scores = Hash.new(0.0)
    rankings.each do |ranking|
      ranking.each_with_index { |id, index| scores[id] += 1.0 / (rrf_k + index + 1) }
    end
    scores.sort_by { |id, score| [ -score, id ] }.map(&:first)
  end

  private

  def scope
    Chunk.with_strategy(@strategy)
  end

  def vector_search(vector, limit)
    scope.nearest_neighbors(:embedding, vector, distance: "cosine")
         .first(limit)
         .map { |chunk| Result.new(chunk: chunk, distance: chunk.neighbor_distance) }
  end

  def hybrid_search(question, vector, k)
    semantic = vector_search(vector, @hybrid_pool)
    lexical_ids = keyword_ids(question)

    ids = self.class.fuse([ semantic.map { |r| r.chunk.id }, lexical_ids ]).first(k)
    known = semantic.index_by { |r| r.chunk.id }
    missing = scope.where(id: ids - known.keys).index_by(&:id)

    ids.map do |id|
      known[id] || Result.new(chunk: missing[id], distance: cosine_distance(missing[id].embedding, vector))
    end
  end

  # Full-text ranking. The question's words are OR-ed (questions are sentences,
  # an AND query would rarely match), minus words that occur in a large share of
  # all chunks: "Mieter" or "kündigen" say nothing in tenancy law.
  def keyword_ids(question)
    terms = lexemes(question) - common_terms
    return [] if terms.empty?

    # The lexemes are already stemmed, so match them as they are ('simple').
    query = terms.map { |term| "'#{term.gsub("'", "''")}'" }.join(" | ")
    tsquery = Chunk.sanitize_sql_array([ "to_tsquery('simple', ?)", query ])
    scope.where("searchable @@ #{tsquery}")
         .order(Arel.sql("ts_rank_cd(searchable, #{tsquery}) DESC, id"))
         .limit(@hybrid_pool)
         .pluck(:id)
  end

  def lexemes(text)
    Chunk.connection.select_values(
      Chunk.sanitize_sql_array([ "SELECT unnest(tsvector_to_array(to_tsvector('german', ?)))", text ])
    )
  end

  # Lexemes present in more than common_term_cutoff of this strategy's chunks.
  def common_terms
    return [] unless @common_term_cutoff

    @common_terms ||= begin
      stats = Chunk.sanitize_sql_array([ "SELECT searchable FROM chunks WHERE strategy = ?", @strategy ])
      sql = Chunk.sanitize_sql_array([ <<~SQL, scope.count * @common_term_cutoff ])
        SELECT word FROM ts_stat(#{Chunk.connection.quote(stats)}) WHERE ndoc > ?
      SQL
      Chunk.connection.select_values(sql)
    end
  end

  def cosine_distance(a, b)
    dot = a.zip(b).sum { |x, y| x * y }
    1 - dot / (Math.sqrt(a.sum { _1 * _1 }) * Math.sqrt(b.sum { _1 * _1 }))
  end
end
