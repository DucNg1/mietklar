module Evaluation
  # Retrieval metrics. Paragraphs are compared without spaces/case,
  # so "§551", "§ 551" and "§ 551 BGB" count as the same.
  module Metrics
    module_function

    # 1.0 if at least one expected paragraph is among the first k results
    def hit_at_k(expected, retrieved, k)
      wanted = normalize_all(expected)
      normalize_all(retrieved.first(k)).any? { |p| wanted.include?(p) } ? 1.0 : 0.0
    end

    # 1.0 only if every expected paragraph is among the first k results
    # (for questions whose answer needs several paragraphs)
    def all_at_k(expected, retrieved, k)
      found = normalize_all(retrieved.first(k))
      normalize_all(expected).all? { |p| found.include?(p) } ? 1.0 : 0.0
    end

    # 1 / rank of the first relevant result (0.0 if none was found)
    def reciprocal_rank(expected, retrieved)
      wanted = normalize_all(expected)
      index = normalize_all(retrieved).index { |p| wanted.include?(p) }
      index ? 1.0 / (index + 1) : 0.0
    end

    def mean(values)
      values = values.compact
      return nil if values.empty?

      values.sum.to_f / values.size
    end

    def normalize(paragraph)
      paragraph.to_s.downcase.delete(" ").delete_suffix("bgb")
    end

    def normalize_all(paragraphs)
      paragraphs.map { |p| normalize(p) }
    end
  end
end
