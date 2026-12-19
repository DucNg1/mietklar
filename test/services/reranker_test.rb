require "test_helper"

class RerankerTest < ActiveSupport::TestCase
  test "parse takes the first JSON array and tolerates text around it" do
    assert_equal [ 3, 1, 2 ], Reranker.parse("Reihenfolge: [3, 1, 2] – fertig", 5)
  end

  test "parse drops positions out of range, duplicates and non-integers" do
    assert_equal [ 2, 1 ], Reranker.parse("[2, 9, 2, 0, \"x\", 1]", 3)
  end

  test "parse returns an empty list for unusable replies" do
    assert_equal [], Reranker.parse("keine Ahnung", 3)
    assert_equal [], Reranker.parse("[1, 2", 3)
    assert_equal [], Reranker.parse(nil, 3)
  end

  test "reorder puts chosen candidates first and fills up in original order" do
    assert_equal %w[c a b], Reranker.reorder(%w[a b c d], [ 3 ], 3)
  end

  test "network failures fall back to the original order instead of raising" do
    reranker = Reranker.new(logger: Logger.new(nil))
    def reranker.ask(*) = raise(Faraday::TimeoutError, "timeout")

    assert_equal %w[a b], reranker.call("Frage?", %w[a b c], k: 2)
  end

  test "reorder without a usable order keeps the original order" do
    assert_equal %w[a b], Reranker.reorder(%w[a b c], [], 2)
  end
end
