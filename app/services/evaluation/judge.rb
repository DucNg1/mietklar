require "json"

module Evaluation
  # LLM-as-judge: rates an answer for
  #   faithful – is every statement supported by the retrieved excerpts?
  #   correct  – does it match the reference answer in substance?
  # Tip: spot-check judge verdicts by hand. A judge can be wrong too.
  class Judge
    INSTRUCTIONS = <<~PROMPT.freeze
      Du bewertest Antworten eines Mietrecht-Assistenten streng und knapp.
      Antworte ausschließlich mit JSON in genau diesem Format:
      {"faithful": true|false, "correct": true|false, "reason": "ein Satz"}
    PROMPT

    def initialize(model: ENV["JUDGE_MODEL"].presence || ENV["LLM_MODEL"].presence)
      @model = model
    end

    def call(question:, reference:, answer:, sources:)
      chat = @model ? RubyLLM.chat(model: @model) : RubyLLM.chat
      chat.with_instructions(INSTRUCTIONS)
      self.class.parse(chat.ask(prompt(question, reference, answer, sources)).content.to_s)
    end

    # Takes the first JSON object from the reply; tolerates text around it.
    def self.parse(content)
      json = content[/\{.*\}/m]
      data = json && JSON.parse(json)
      return { "faithful" => nil, "correct" => nil, "parse_error" => content } unless data.is_a?(Hash)

      data.slice("faithful", "correct", "reason")
    rescue JSON::ParserError
      { "faithful" => nil, "correct" => nil, "parse_error" => content }
    end

    private

    def prompt(question, reference, answer, sources)
      excerpts = sources.map { |r| "#{r.chunk.citation}: #{r.chunk.content}" }.join("\n\n")

      <<~PROMPT
        Frage: #{question}

        Auszüge, die der Assistent bekommen hat:
        #{excerpts}

        Referenzantwort: #{reference}

        Antwort des Assistenten: #{answer}

        faithful = Ist jede Aussage durch die Auszüge gedeckt?
        correct = Stimmt die Antwort inhaltlich mit der Referenzantwort überein?
      PROMPT
    end
  end
end
