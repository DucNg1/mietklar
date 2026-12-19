namespace :eval do
  run = lambda do |with_answers:, with_judge: false|
    Evaluation::Runner.new(
      strategy: ENV.fetch("STRATEGY", Rails.configuration.x.rag.chunk_strategy),
      k: ENV.fetch("K", Rails.configuration.x.rag.top_k).to_i,
      search: ENV.fetch("SEARCH", Rails.configuration.x.rag.search_mode),
      rerank: ENV.fetch("RERANK", Rails.configuration.x.rag.rerank ? "1" : "0") == "1",
      with_answers: with_answers,
      with_judge: with_judge
    ).call
  end

  desc "Measure retrieval only (cheap, embeddings only): Hit@k, MRR"
  task retrieval: :environment do
    run.call(with_answers: false)
  end

  desc "Retrieval + answers incl. refusal check; JUDGE=1 adds LLM-as-judge"
  task full: :environment do
    run.call(with_answers: true, with_judge: ENV["JUDGE"] == "1")
  end
end
