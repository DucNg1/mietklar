module Ingest
  # Splits paragraphs into chunks. Two strategies, so the eval can compare them:
  #   paragraph – one chunk per §, long ones split at subsection boundaries
  #   fixed     – fixed-size character windows with overlap (classic baseline)
  class Chunker
    STRATEGIES = %w[paragraph fixed].freeze

    Piece = Struct.new(:paragraph, :title, :content, :position, :strategy, keyword_init: true) do
      # Title + citation are embedded too: they carry a lot of meaning.
      def embedding_text
        "#{paragraph} BGB – #{title}\n\n#{content}"
      end
    end

    def initialize(strategy:, max_chars: 2000, fixed_size: 500, overlap: 100)
      raise ArgumentError, "Unbekannte Strategie: #{strategy}" unless STRATEGIES.include?(strategy)
      raise ArgumentError, "overlap muss kleiner als fixed_size sein" unless overlap < fixed_size

      @strategy = strategy
      @max_chars = max_chars
      @fixed_size = fixed_size
      @overlap = overlap
    end

    def call(norms)
      norms.flat_map do |norm|
        texts = @strategy == "paragraph" ? by_paragraph(norm) : fixed_windows(norm.text)
        texts.each_with_index.map do |content, position|
          Piece.new(paragraph: norm.paragraph, title: norm.title, content: content,
                    position: position, strategy: @strategy)
        end
      end
    end

    private

    # Greedily packs subsections into chunks of at most max_chars.
    # A single subsection that is longer stays whole.
    def by_paragraph(norm)
      norm.absaetze.each_with_object([]) do |absatz, chunks|
        if chunks.any? && chunks.last.length + absatz.length + 2 <= @max_chars
          chunks.last << "\n\n" << absatz
        else
          chunks << absatz.dup
        end
      end
    end

    def fixed_windows(text)
      step = @fixed_size - @overlap
      windows = []
      start = 0
      loop do
        windows << text[start, @fixed_size]
        break if start + @fixed_size >= text.length

        start += step
      end
      windows
    end
  end
end
