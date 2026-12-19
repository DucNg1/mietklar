# Retrieval + generation: finds matching paragraphs and lets the LLM
# answer only from them, with citations.
class Answerer
  REFUSAL = "Dazu finde ich im Mietrecht des BGB keine Antwort.".freeze

  INSTRUCTIONS = <<~PROMPT.freeze
    Du beantwortest Fragen zum deutschen Mietrecht.
    Regeln:
    - Nutze ausschließlich die bereitgestellten Auszüge aus dem BGB.
    - Belege jede Aussage mit dem Paragraphen in eckigen Klammern, z. B. [§ 551 BGB].
    - Wenn die Auszüge die Frage nicht beantworten, antworte exakt: "#{REFUSAL}"
    - Antworte kurz, in einfacher Sprache und ohne Rechtsberatung.
  PROMPT

  Answer = Struct.new(:text, :sources, :refused, keyword_init: true)

  def initialize(retriever: Retriever.new, model: ENV["LLM_MODEL"].presence)
    @retriever = retriever
    @model = model
  end

  def call(question, k: Rails.configuration.x.rag.top_k)
    sources = @retriever.call(question, k: k)

    chat = @model ? RubyLLM.chat(model: @model) : RubyLLM.chat
    chat.with_instructions(INSTRUCTIONS)
    text = chat.ask(self.class.build_prompt(question, sources)).content.to_s.strip

    Answer.new(text: text, sources: sources, refused: text.include?(REFUSAL))
  end

  def self.build_prompt(question, sources)
    context = sources.each_with_index.map do |result, i|
      chunk = result.chunk
      "[#{i + 1}] #{chunk.citation} – #{chunk.title}\n#{chunk.content}"
    end

    <<~PROMPT
      Auszüge aus dem BGB:

      #{context.join("\n\n")}

      Frage: #{question}
    PROMPT
  end
end
