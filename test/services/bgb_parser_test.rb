require "test_helper"

class BgbParserTest < ActiveSupport::TestCase
  setup do
    @norms = Ingest::BgbParser.new(from: "535", to: "580a").parse(file_fixture("bgb_sample.xml").read)
  end

  test "keeps only tenancy-law paragraphs within the range" do
    assert_equal [ "§ 551", "§ 556a" ], @norms.map(&:paragraph)
  end

  test "skips headings, repealed paragraphs and paragraphs outside the range" do
    refute_includes @norms.map(&:paragraph), "§ 433"
    refute_includes @norms.map(&:paragraph), "§ 564a"
    refute_includes @norms.map(&:paragraph), "§ 581"
  end

  test "reads title and subsections with normalized whitespace" do
    norm = @norms.first
    assert_equal "Begrenzung und Anlage von Mietsicherheiten", norm.title
    assert_equal 2, norm.absaetze.size
    assert norm.absaetze.first.start_with?("(1) Hat der Mieter dem Vermieter für")
    refute_includes norm.text, "Fußnote"
  end
end
