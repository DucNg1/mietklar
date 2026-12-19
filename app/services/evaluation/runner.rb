require "json"
require "yaml"

module Evaluation
  # Runs every question in eval/questions.yml through the system,
  # computes metrics and saves a result file in eval/results/.
  class Runner
    def initialize(questions_path: Rails.root.join("eval/questions.yml"),
                   results_dir: Rails.root.join("eval/results"),
                   strategy: Rails.configuration.x.rag.chunk_strategy,
                   k: Rails.configuration.x.rag.top_k,
                   search: Rails.configuration.x.rag.search_mode,
                   rerank: Rails.configuration.x.rag.rerank,
                   with_answers: false,
                   with_judge: false)
      @questions_path = questions_path
      @results_dir = results_dir
      @strategy = strategy
      @k = k
      @search = search
      @rerank = rerank
      @with_answers = with_answers
      @with_judge = with_answers && with_judge
    end

    def call
      questions = YAML.load_file(@questions_path).fetch("questions")
      retriever = Retriever.new(strategy: @strategy, mode: @search, rerank: @rerank)
      @answerer = Answerer.new(retriever: retriever) if @with_answers
      @retriever = retriever
      @judge = Judge.new if @with_judge

      rows = questions.each_with_index.map do |question, i|
        puts "[#{i + 1}/#{questions.size}] #{question['question']}"
        evaluate(question)
      end

      summary = summarize(rows)
      path = write(summary, rows)
      print_report(summary, path)
      summary
    end

    private

    def evaluate(question)
      expected = Array(question["expected_paragraphs"])
      answerable = question.fetch("type", "answerable") == "answerable"
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

      if @with_answers
        answer = @answerer.call(question["question"], k: @k)
        sources = answer.sources
      else
        sources = @retriever.call(question["question"], k: @k)
      end

      retrieved = sources.map { |r| r.chunk.paragraph }
      row = {
        "id" => question["id"], "question" => question["question"],
        "type" => answerable ? "answerable" : "out_of_scope",
        "category" => question.fetch("category", "standard"),
        "expected" => expected, "retrieved" => retrieved,
        "latency_s" => (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(2)
      }

      if answerable
        # requires_all: the answer needs every expected paragraph, not just one
        hit = question["requires_all"] ? :all_at_k : :hit_at_k
        row["hit"] = Metrics.public_send(hit, expected, retrieved, @k)
        row["reciprocal_rank"] = Metrics.reciprocal_rank(expected, retrieved)
      end

      if answer
        row["answer"] = answer.text
        row["refused"] = answer.refused
        if @judge && answerable && !answer.refused
          row["judge"] = @judge.call(question: question["question"], reference: question["reference_answer"],
                                     answer: answer.text, sources: sources)
        end
      end

      row
    end

    def summarize(rows)
      summary = scores(rows).merge(
        "run_at" => Time.current.iso8601,
        "strategy" => @strategy,
        "search" => @search,
        "rerank" => @rerank,
        "rerank_model" => ((ENV["RERANK_MODEL"].presence || ENV["LLM_MODEL"].presence) if @rerank),
        "k" => @k,
        "embedding_model" => Rails.configuration.x.rag.embedding_model,
        "llm_model" => (ENV["LLM_MODEL"].presence if @with_answers),
        "questions" => rows.size
      )
      summary["by_category"] = rows.group_by { |r| r["category"] }.sort.to_h do |category, group|
        [ category, scores(group).merge("questions" => group.size) ]
      end
      summary
    end

    # Metrics for a set of rows (all questions, or one category).
    def scores(rows)
      answerable = rows.select { |r| r["type"] == "answerable" }
      out_of_scope = rows - answerable
      as_score = ->(flag) { flag.nil? ? nil : (flag ? 1.0 : 0.0) }

      summary = {
        "hit_at_k" => Metrics.mean(answerable.map { |r| r["hit"] }),
        "mrr" => Metrics.mean(answerable.map { |r| r["reciprocal_rank"] }),
        "avg_latency_s" => Metrics.mean(rows.map { |r| r["latency_s"] })
      }

      if @with_answers
        summary["refusal_accuracy"] = Metrics.mean(out_of_scope.map { |r| as_score.call(r["refused"]) })
        summary["false_refusal_rate"] = Metrics.mean(answerable.map { |r| as_score.call(r["refused"]) })
      end

      if @with_judge
        verdicts = answerable.filter_map { |r| r["judge"] }
        summary["faithfulness"] = Metrics.mean(verdicts.map { |v| as_score.call(v["faithful"]) })
        summary["correctness"] = Metrics.mean(verdicts.map { |v| as_score.call(v["correct"]) })
      end

      summary
    end

    def write(summary, rows)
      FileUtils.mkdir_p(@results_dir)
      mode = @with_judge ? "judge" : (@with_answers ? "full" : "retrieval")
      path = @results_dir.join("#{Time.current.strftime('%Y-%m-%d_%H%M')}_#{variant.gsub(', ', '_')}_k#{@k}_#{mode}.json")
      File.write(path, JSON.pretty_generate("summary" => summary, "rows" => rows))
      path
    end

    def print_categories(by_category, fmt)
      puts
      puts "| Kategorie | Fragen | Hit@#{@k} | MRR | Ablehnung korrekt | Fälschlich abgelehnt | Correctness |"
      puts "|---|---|---|---|---|---|---|"
      by_category.each do |category, s|
        puts "| #{category} | #{s['questions']} | #{fmt.call(s['hit_at_k'])} | #{fmt.call(s['mrr'])} | " \
             "#{fmt.call(s['refusal_accuracy'])} | #{fmt.call(s['false_refusal_rate'])} | #{fmt.call(s['correctness'])} |"
      end
    end

    def variant
      [ @strategy, @search, ("rerank" if @rerank) ].compact.join(", ")
    end

    def print_report(summary, path)
      fmt = ->(value) { value.nil? ? "–" : format("%.2f", value) }

      puts
      puts "Ergebnis (#{summary['questions']} Fragen) → #{path.relative_path_from(Rails.root)}"
      puts
      puts "| Variante | Hit@#{@k} | MRR | Ablehnung korrekt | Faithfulness | Correctness | Ø Latenz (s) |"
      puts "|---|---|---|---|---|---|---|"
      puts "| #{variant}, k=#{@k} | #{fmt.call(summary['hit_at_k'])} | #{fmt.call(summary['mrr'])} | " \
           "#{fmt.call(summary['refusal_accuracy'])} | #{fmt.call(summary['faithfulness'])} | " \
           "#{fmt.call(summary['correctness'])} | #{fmt.call(summary['avg_latency_s'])} |"
      print_categories(summary["by_category"], fmt) if summary["by_category"].size > 1
      puts
      puts "Tipp: Diese Zeile in die Ergebnistabelle im README kopieren."
    end
  end
end
