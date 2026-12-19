require "test_helper"

class EvaluationTest < ActiveSupport::TestCase
  M = Evaluation::Metrics

  test "hit@k counts a hit when an expected paragraph is in the top k" do
    assert_equal 1.0, M.hit_at_k([ "§ 551" ], [ "§ 535", "§551", "§ 556" ], 2)
    assert_equal 0.0, M.hit_at_k([ "§ 551" ], [ "§ 535", "§ 556", "§ 551" ], 2)
  end

  test "reciprocal rank uses the first relevant hit" do
    assert_equal 1.0, M.reciprocal_rank([ "§ 573" ], [ "§ 573 BGB", "§ 573c" ])
    assert_equal 0.5, M.reciprocal_rank([ "§ 543", "§ 569" ], [ "§ 535", "§ 569", "§ 543" ])
    assert_equal 0.0, M.reciprocal_rank([ "§ 551" ], [ "§ 535" ])
  end

  test "all@k needs every expected paragraph in the top k" do
    assert_equal 1.0, M.all_at_k([ "§ 558", "§ 561" ], [ "§ 561", "§ 535", "§ 558" ], 3)
    assert_equal 0.0, M.all_at_k([ "§ 558", "§ 561" ], [ "§ 561", "§ 535", "§ 558" ], 2)
  end

  test "suffixes stay distinct: § 573 is not § 573c" do
    assert_equal 0.0, M.hit_at_k([ "§ 573" ], [ "§ 573c" ], 5)
  end

  test "mean ignores nil and returns nil for empty lists" do
    assert_in_delta 0.5, M.mean([ 1.0, 0.0, nil ])
    assert_nil M.mean([])
  end

  test "judge parser tolerates text around the JSON" do
    verdict = Evaluation::Judge.parse(%(Hier: {"faithful": true, "correct": false, "reason": "x"} Ende))
    assert_equal({ "faithful" => true, "correct" => false, "reason" => "x" }, verdict)
  end

  test "judge parser reports broken replies instead of crashing" do
    assert Evaluation::Judge.parse("kein JSON").key?("parse_error")
    assert Evaluation::Judge.parse("{ kaputt }").key?("parse_error")
  end
end
