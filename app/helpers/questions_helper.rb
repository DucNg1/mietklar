module QuestionsHelper
  # Topics on the start page, each with example questions (links to ?q=...).
  TOPICS = [
    { title: "Kaution", scope: "§ 551", questions: [
      "Wie hoch darf die Mietkaution maximal sein?",
      "Muss ich die Kaution auf einmal bezahlen?"
    ] },
    { title: "Kündigung", scope: "§§ 568–576", questions: [
      "Mit welcher Frist kann ich als Mieter kündigen?",
      "Darf mein Vermieter wegen Eigenbedarf kündigen?"
    ] },
    { title: "Miethöhe", scope: "§§ 556d–561", questions: [
      "Um wie viel darf meine Miete steigen?",
      "Gilt die Mietpreisbremse auch für Neubauten?"
    ] },
    { title: "Mängel", scope: "§§ 536–536d", questions: [
      "Die Heizung ist ausgefallen. Darf ich die Miete mindern?",
      "Muss ich Schimmel dem Vermieter melden?"
    ] },
    { title: "Nebenkosten", scope: "§§ 556–560", questions: [
      "Bis wann muss die Nebenkostenabrechnung kommen?",
      "Wie werden die Nebenkosten verteilt?"
    ] },
    { title: "Modernisierung", scope: "§§ 554–559", questions: [
      "Darf ich ein Balkonkraftwerk anbringen?",
      "Wie viel der Modernisierungskosten darf der Vermieter umlegen?"
    ] }
  ].freeze

  # A bracketed citation like "[§ 551 BGB]" or "[§ 555b Nr. 1 BGB; § 536 Abs. 1a BGB]".
  # No angle brackets inside, so it never spans HTML tags.
  CITATION = /\[(§[^\[\]<>]{1,120}?)\]/
  PARAGRAPH_NUMBER = /§§?\s*(\d+[a-z]?)/

  # One law paragraph in the sources panel; several retrieved chunks of the
  # same paragraph are merged into one entry.
  LawSource = Struct.new(:number, :citation, :title, :contents, :cited, keyword_init: true) do
    def anchor = "quelle-#{number}"
  end

  def topics
    TOPICS
  end

  # Paragraph numbers the answer cites, in order of first mention ("551", "573c").
  def cited_numbers(text)
    text.to_s.scan(CITATION).flatten.flat_map { |citation| citation.scan(PARAGRAPH_NUMBER).flatten }.uniq
  end

  # Retrieved chunks grouped by paragraph: cited paragraphs first (in the
  # order the answer cites them), then the others in retrieval order.
  def law_sources(answer)
    cited = cited_numbers(answer.text)
    groups = answer.sources.group_by { |result| paragraph_number(result.chunk) }

    sources = groups.map do |number, results|
      chunks = results.map(&:chunk).sort_by(&:position)
      LawSource.new(number: number, citation: chunks.first.citation, title: chunks.first.title,
                    contents: chunks.map(&:content), cited: cited.include?(number))
    end
    sources.sort_by.with_index { |source, i| [ cited.index(source.number) || cited.size, i ] }
  end

  # Renders the model's answer: paragraphs, bullet and numbered lists, **bold**
  # and citations that link to the sources panel. The whole text is
  # HTML-escaped first; only the fixed tags added here are markup.
  def format_answer(text, sources)
    anchors = sources.to_h { |source| [ source.number, source.anchor ] }
    blocks = answer_blocks(ERB::Util.html_escape(text.to_s).to_str)

    html = blocks.map do |type, lines|
      items = lines.map { |line| inline_markup(line, anchors) }
      case type
      when :ul then "<ul>#{items.map { |item| "<li>#{item}</li>" }.join}</ul>"
      when :ol then "<ol>#{items.map { |item| "<li>#{item}</li>" }.join}</ol>"
      else "<p>#{items.join('<br>')}</p>"
      end
    end
    html.join("\n").html_safe # rubocop:disable Rails/OutputSafety -- built from escaped text and fixed tags
  end

  private

  BULLET = /\A\s*[-*•]\s+/
  NUMBERED = /\A\s*\d+[.)]\s+/

  # Groups lines into [type, lines] blocks: :ul, :ol or :p (split at blank lines).
  def answer_blocks(text)
    text.lines.map(&:rstrip).each_with_object([]) do |line, blocks|
      type = if line.match?(BULLET) then :ul
      elsif line.match?(NUMBERED) then :ol
      elsif line.strip.empty? then nil
      else :p
      end
      next blocks << [ :gap, [] ] if type.nil?

      content = line.sub(BULLET, "").sub(NUMBERED, "").sub(/\A#+\s+/, "")
      if blocks.last&.first == type
        blocks.last.last << content
      else
        blocks << [ type, [ content ] ]
      end
    end.reject { |type, _| type == :gap }
  end

  def inline_markup(line, anchors)
    line = line.gsub(/\*\*(.+?)\*\*/, '<strong>\1</strong>')
    line.gsub(CITATION) do
      label = Regexp.last_match(1)
      anchor = anchors[label[PARAGRAPH_NUMBER, 1]]
      anchor ? %(<a class="cite" href="##{anchor}">#{label}</a>) : %(<span class="cite">#{label}</span>)
    end
  end

  def paragraph_number(chunk)
    chunk.paragraph.to_s[/\d+[a-z]?/]
  end
end
