require "test_helper"

class ChunkerTest < ActiveSupport::TestCase
  Norm = Ingest::BgbParser::Norm

  test "paragraph strategy: one chunk per short paragraph" do
    norm = Norm.new(paragraph: "§ 551", title: "Kaution", absaetze: [ "(1) Eins.", "(2) Zwei." ])
    pieces = Ingest::Chunker.new(strategy: "paragraph").call([ norm ])

    assert_equal 1, pieces.size
    assert_equal "(1) Eins.\n\n(2) Zwei.", pieces.first.content
    assert_equal "§ 551 BGB – Kaution\n\n(1) Eins.\n\n(2) Zwei.", pieces.first.embedding_text
  end

  test "paragraph strategy: splits long paragraphs at subsection boundaries" do
    norm = Norm.new(paragraph: "§ 573", title: "Kündigung", absaetze: [ "a" * 60, "b" * 60, "c" * 60 ])
    pieces = Ingest::Chunker.new(strategy: "paragraph", max_chars: 130).call([ norm ])

    assert_equal [ 2, 1 ], pieces.map { |p| p.content.split("\n\n").size }
    assert_equal [ 0, 1 ], pieces.map(&:position)
    assert pieces.all? { |p| p.paragraph == "§ 573" }
  end

  test "fixed strategy: windows with overlap cover the whole text" do
    text = ("0123456789" * 25) # 250 characters
    norm = Norm.new(paragraph: "§ 535", title: "Mietvertrag", absaetze: [ text ])
    pieces = Ingest::Chunker.new(strategy: "fixed", fixed_size: 100, overlap: 20).call([ norm ])

    assert_equal [ 100, 100, 90 ], pieces.map { |p| p.content.length }
    assert_equal text[80, 20], pieces[1].content[0, 20]
    assert pieces.last.content.end_with?(text[-10..])
  end

  test "rejects unknown strategies" do
    assert_raises(ArgumentError) { Ingest::Chunker.new(strategy: "magic") }
  end
end
