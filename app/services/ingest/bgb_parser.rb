require "nokogiri"

module Ingest
  # Reads the gesetze-im-internet.de XML and returns the paragraphs in a range
  # (default: residential tenancy law, §§ 535–580a BGB) with their subsections.
  class BgbParser
    Norm = Struct.new(:paragraph, :title, :absaetze, keyword_init: true) do
      def text
        absaetze.join("\n\n")
      end
    end

    PARAGRAPH = /\A§\s*(\d+)\s*([a-z]*)\z/

    def initialize(from: "535", to: "580a")
      @from = sort_key(from)
      @to = sort_key(to)
    end

    def parse(xml)
      Nokogiri::XML(xml).xpath("//norm").filter_map { |node| build_norm(node) }
    end

    private

    def build_norm(node)
      match = PARAGRAPH.match(clean(node.at_xpath("./metadaten/enbez")&.text))
      return unless match && in_range?([ match[1].to_i, match[2] ])

      title = clean(node.at_xpath("./metadaten/titel")&.text)
      absaetze = node.xpath("./textdaten/text/Content/P").map { |p| clean(p.text) }.reject(&:empty?)
      return if absaetze.empty? || repealed?(title, absaetze)

      Norm.new(paragraph: "§ #{match[1]}#{match[2]}", title: title, absaetze: absaetze)
    end

    def in_range?(key)
      (key <=> @from) >= 0 && (key <=> @to) <= 0
    end

    def sort_key(paragraph)
      number, suffix = paragraph.to_s.match(/(\d+)\s*([a-z]*)/).captures
      [ number.to_i, suffix ]
    end

    def repealed?(title, absaetze)
      title.match?(/weggefallen/i) || absaetze.all? { |a| a.match?(/\A\(?weggefallen\)?\z|\A-\z/i) }
    end

    # Collapses all whitespace (incl. non-breaking spaces) into single spaces
    def clean(text)
      text.to_s.gsub(/[[:space:]]+/, " ").strip
    end
  end
end
