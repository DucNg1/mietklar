require "json"

# Re-sorts retrieval candidates with an LLM (listwise reranking).
# Vector search finds the right paragraph almost always within the top 30,
# but often not in first place; the reranker reads question and law text
# together and picks the best ones.
#
# If the reply cannot be used or the API call fails, the original order is
# kept, so a reranker problem never breaks retrieval.
class Reranker
  INSTRUCTIONS = <<~PROMPT.freeze
    Du ordnest Auszüge aus dem BGB nach ihrer Relevanz für eine Frage zum Mietrecht.
    Relevant ist ein Auszug, wenn er die Regel enthält, mit der sich die Frage beantworten lässt.
    Antworte ausschließlich mit einem JSON-Array der Auszugsnummern, der relevanteste zuerst,
    zum Beispiel [4, 1, 12]. Nenne die 10 relevantesten Auszüge.
  PROMPT

  # API errors (RubyLLM::Error) plus network failures, which RubyLLM does not
  # wrap: connection errors and timeouts arrive as Faraday or Timeout errors.
  FAILURES = [ RubyLLM::Error, Faraday::Error, Timeout::Error ].freeze

  def initialize(model: ENV["RERANK_MODEL"].presence || ENV["LLM_MODEL"].presence, logger: Rails.logger)
    @model = model
    @logger = logger
  end

  # results: Retriever::Result list, best vector match first.
  def call(question, results, k:)
    return results.first(k) if results.size <= 1

    reply = ask(question, results)
    order = self.class.parse(reply, results.size)
    if reply.strip == "[]"
      # The model found nothing relevant (typical for questions outside tenancy
      # law). Keep the vector order; the Answerer will refuse.
      @logger.info("Reranker: kein Auszug relevant (Frage: #{question.inspect})")
    elsif order.empty?
      @logger.warn("Reranker: unbrauchbare Antwort, behalte Vektor-Reihenfolge " \
                   "(Frage: #{question.inspect}, Antwort: #{reply.to_s.first(200).inspect})")
    end
    self.class.reorder(results, order, k)
  rescue *FAILURES => e
    @logger.warn("Reranker: #{e.class}: #{e.message}, behalte Vektor-Reihenfolge")
    results.first(k)
  end

  # Takes the first JSON array from the reply and keeps valid, unique
  # 1-based positions. Returns [] for replies that cannot be used.
  def self.parse(content, count)
    array = JSON.parse(content.to_s[/\[[^\[\]]*\]/] || "[]")
    array.grep(Integer).select { |n| n.between?(1, count) }.uniq
  rescue JSON::ParserError
    []
  end

  # Candidates named by the model come first, in its order; the rest follow
  # in their original order, so k results are always returned when available.
  def self.reorder(results, order, k)
    chosen = order.map { |position| results[position - 1] }
    (chosen + (results - chosen)).first(k)
  end

  private

  def ask(question, results)
    chat = @model ? RubyLLM.chat(model: @model) : RubyLLM.chat
    chat.with_instructions(INSTRUCTIONS)
    chat.ask(prompt(question, results)).content.to_s
  end

  def prompt(question, results)
    excerpts = results.each_with_index.map do |result, i|
      chunk = result.chunk
      "[#{i + 1}] #{chunk.citation} – #{chunk.title}\n#{chunk.content}"
    end

    <<~PROMPT
      Frage: #{question}

      Auszüge:

      #{excerpts.join("\n\n")}
    PROMPT
  end
end
