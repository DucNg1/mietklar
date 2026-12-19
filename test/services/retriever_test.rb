require "test_helper"

class RetrieverTest < ActiveSupport::TestCase
  # Returns a fixed vector, so tests need no API and control the vector ranking.
  class FakeEmbedder
    def initialize(vector) = @vector = vector
    def embed_one(_text) = @vector
  end

  DIMENSIONS = Rails.configuration.x.rag.embedding_dimensions

  # Tests never call the LLM: rerank is off unless a test passes a fake reranker,
  # even if RAG_RERANK=1 is set in a local .env.
  def retriever(mode: "vector", **options)
    Retriever.new(embedder: FakeEmbedder.new(axis(0)), strategy: "test", mode: mode, rerank: false, **options)
  end

  def axis(index)
    Array.new(DIMENSIONS, 0.0).tap { |v| v[index] = 1.0 }
  end

  def chunk(paragraph, title, content, embedding)
    Chunk.create!(source: "BGB", paragraph: paragraph, title: title, content: content,
                  strategy: "test", embedding: embedding)
  end

  setup do
    # The question vector points at axis 0: § 1 is the closest by vector,
    # § 3 is the farthest but the only one mentioning "Pfandrecht".
    chunk("§ 1", "Miete", "Der Mieter zahlt die Miete an den Vermieter.", axis(0))
    chunk("§ 2", "Kündigung", "Der Mieter kann kündigen.", axis(0).each_with_index.map { |x, i| i == 1 ? 0.5 : x })
    chunk("§ 3", "Vermieterpfandrecht", "Der Vermieter hat ein Pfandrecht an den Sachen des Mieters.", axis(2))
  end

  # With only three chunks every term is in a third of them, so the default
  # cutoff (25 %) would drop them all; 50 % drops only terms in 2+ chunks.
  def search(mode, question, k: 2, common_term_cutoff: 0.5, **options)
    retriever(mode: mode, common_term_cutoff: common_term_cutoff, **options)
      .call(question, k: k)
             .map { |result| result.chunk.paragraph }
  end

  test "fuse ranks ids that several lists agree on first" do
    assert_equal %w[b a d c], Retriever.fuse([ %w[a b c], %w[b d] ])
  end

  test "fuse keeps a single ranking unchanged" do
    assert_equal %w[x y z], Retriever.fuse([ %w[x y z] ])
  end

  test "vector mode ranks by embedding only" do
    assert_equal [ "§ 1", "§ 2" ], search("vector", "Gibt es ein Pfandrecht?")
  end

  test "hybrid mode brings in an exact keyword match the vectors miss" do
    assert_includes search("hybrid", "Gibt es ein Pfandrecht?"), "§ 3"
  end

  test "hybrid results carry a cosine distance for every chunk" do
    results = retriever(mode: "hybrid", common_term_cutoff: 0.5).call("Gibt es ein Pfandrecht?", k: 3)
    pfandrecht = results.find { |r| r.chunk.paragraph == "§ 3" }
    assert_in_delta 1.0, pfandrecht.distance, 1e-6
  end

  test "terms found in most chunks count as common and are left out of the keyword search" do
    common = retriever(common_term_cutoff: 0.5).send(:common_terms)

    assert_includes common, "miet"          # Mieter/Miete: in all three chunks
    assert_not_includes common, "pfandrecht" # only in § 3
  end

  # Reverses the candidates and records how many it was given.
  class FakeReranker
    attr_reader :received

    def call(_question, results, k:)
      @received = results.size
      results.reverse.first(k)
    end
  end

  test "with a reranker, more candidates are fetched and the reranker picks the top k" do
    reranker = FakeReranker.new
    found = retriever(rerank_candidates: 30, reranker: reranker).call("Pfandrecht?", k: 1)

    assert_equal 3, reranker.received # all three chunks, not just k
    assert_equal [ "§ 3" ], found.map { |r| r.chunk.paragraph }
  end

  test "the rerank candidate count does not shrink hybrid search without reranking" do
    # With a pool of only one vector candidate, § 2 (neither closest nor a
    # keyword match) would drop out; hybrid search keeps its own pool size.
    found = search("hybrid", "Gibt es ein Pfandrecht?", k: 3, rerank_candidates: 1)
    assert_equal [ "§ 1", "§ 2", "§ 3" ], found.sort
  end

  test "unknown modes are rejected" do
    assert_raises(ArgumentError) { retriever(mode: "magic") }
  end
end
