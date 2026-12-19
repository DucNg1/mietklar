class QuestionsController < ApplicationController
  # GET /?q=... – a GET form keeps questions shareable as links.
  def index
    @question = params[:q].to_s.strip
    return if @question.blank?

    @answer = Answerer.new.call(@question)
  rescue RubyLLM::Error => e
    @error = "Die KI-Anfrage ist fehlgeschlagen: #{e.message}"
  end
end
