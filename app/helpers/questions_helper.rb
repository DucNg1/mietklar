module QuestionsHelper
  EXAMPLE_QUESTIONS = [
    "Wie hoch darf die Mietkaution maximal sein?",
    "Mit welcher Frist kann ich als Mieter kündigen?",
    "Darf der Vermieter die Miete einfach erhöhen?",
    "Wann darf ich die Miete mindern?"
  ].freeze

  # Matches citations like "[§ 551 BGB]" or "[§ 573c Abs. 1 BGB]".
  # Excludes angle brackets so it can never match across HTML tags.
  CITATION = /\[(§§?\s*(\d+[a-z]?)[^\[\]<>]{0,60}?)\]/

  def example_questions
    EXAMPLE_QUESTIONS
  end

  # Formats the answer and turns citations into badges that jump to
  # the matching source below, when that source was retrieved.
  def render_answer(text, sources)
    anchors = {}
    sources.each_with_index { |result, i| anchors[paragraph_number(result.chunk)] ||= source_anchor(i) }

    # simple_format sanitizes; the substitution only wraps already-escaped text.
    simple_format(text).gsub(CITATION) do
      label, number = Regexp.last_match(1), Regexp.last_match(2)
      if (anchor = anchors[number])
        %(<a class="cite" href="##{anchor}">#{label}</a>)
      else
        %(<span class="cite">#{label}</span>)
      end
    end.html_safe
  end

  # Index-based, so several chunks of the same paragraph keep unique ids.
  def source_anchor(index)
    "quelle-#{index + 1}"
  end

  # Cosine distance (0 = identical) as a rounded similarity percentage.
  def similarity_percent(distance)
    ((1 - distance.to_f).clamp(0, 1) * 100).round
  end

  private

  def paragraph_number(chunk)
    chunk.paragraph.to_s[/\d+[a-z]?/]
  end
end
