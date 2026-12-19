require "test_helper"

class QuestionsHelperTest < ActionView::TestCase
  Chunk = Struct.new(:paragraph, :title, :content, :position, keyword_init: true) do
    def citation = "#{paragraph} BGB"
  end
  Result = Struct.new(:chunk, :distance)
  Answer = Struct.new(:text, :sources)

  def result(paragraph, content = "Text", position: 0)
    Result.new(Chunk.new(paragraph: paragraph, title: "Titel #{paragraph}", content: content, position: position), 0.3)
  end

  def source(number) = QuestionsHelper::LawSource.new(number: number)

  test "model output is escaped, so HTML in the answer is never rendered" do
    html = format_answer("<script>alert(1)</script> und <b>fett</b>", [])

    assert_not_includes html, "<script>"
    assert_not_includes html, "<b>"
    assert_includes html, "&lt;script&gt;"
  end

  test "paragraphs, bullet lists, numbered lists and bold are rendered" do
    html = format_answer("Erster Absatz.\n\n- **Punkt** eins\n- Punkt zwei\n\n1. Schritt\n2. Schritt", [])

    assert_includes html, "<p>Erster Absatz.</p>"
    assert_includes html, "<ul><li><strong>Punkt</strong> eins</li><li>Punkt zwei</li></ul>"
    assert_includes html, "<ol><li>Schritt</li><li>Schritt</li></ol>"
  end

  test "citations link to a retrieved source and stay plain text otherwise" do
    html = format_answer("Drei Monatsmieten [§ 551 Abs. 1 BGB], siehe auch [§ 573 BGB].", [ source("551") ])

    assert_includes html, %(<a class="cite" href="#quelle-551">§ 551 Abs. 1 BGB</a>)
    assert_includes html, %(<span class="cite">§ 573 BGB</span>)
  end

  test "cited numbers are found in multi-citations, in order of first mention" do
    text = "A [§ 555b Nr. 1 BGB; § 536 Abs. 1a BGB]. B [§ 536 BGB]. C [§ 573c BGB]."
    assert_equal %w[555b 536 573c], cited_numbers(text)
  end

  test "sources merge chunks of one paragraph and list cited paragraphs first" do
    answer = Answer.new("Siehe [§ 561 BGB] und [§ 558 BGB].", [
      result("§ 558", "Absatz 3", position: 1), result("§ 558a"), result("§ 558", "Absatz 1", position: 0), result("§ 561")
    ])
    sources = law_sources(answer)

    assert_equal %w[561 558 558a], sources.map(&:number)
    assert_equal [ true, true, false ], sources.map(&:cited)
    assert_equal [ "Absatz 1", "Absatz 3" ], sources[1].contents
  end
end
