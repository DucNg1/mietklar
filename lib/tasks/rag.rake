namespace :rag do
  desc "Load BGB tenancy law, chunk it, embed it (STRATEGY=paragraph|fixed)"
  task ingest: :environment do
    strategy = ENV.fetch("STRATEGY", Rails.configuration.x.rag.chunk_strategy)

    norms = Ingest::BgbParser.new.parse(Ingest::BgbSource.new.read)
    abort "Keine Paragraphen gefunden. Stimmt das XML?" if norms.empty?

    pieces = Ingest::Chunker.new(strategy: strategy).call(norms)
    puts "#{norms.size} Paragraphen → #{pieces.size} Chunks (#{strategy}). Erzeuge Embeddings …"

    vectors = Embedder.new.embed_many(pieces.map(&:embedding_text))

    Chunk.transaction do
      Chunk.where(source: "BGB", strategy: strategy).delete_all
      pieces.zip(vectors).each do |piece, vector|
        Chunk.create!(source: "BGB", paragraph: piece.paragraph, title: piece.title,
                      content: piece.content, position: piece.position,
                      strategy: strategy, embedding: vector)
      end
    end

    puts "Fertig: #{Chunk.with_strategy(strategy).count} Chunks gespeichert."
  end

  desc 'Ask a question in the terminal: bin/rails rag:ask Q="Wie hoch darf die Kaution sein?"'
  task ask: :environment do
    question = ENV["Q"].presence or abort 'Bitte Frage angeben: bin/rails rag:ask Q="..."'
    answer = Answerer.new.call(question)

    puts answer.text
    puts
    puts "Quellen:"
    answer.sources.each do |r|
      puts "  #{r.chunk.citation} – #{r.chunk.title} (Distanz #{r.distance.round(3)})"
    end
  end
end
