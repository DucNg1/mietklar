class QuestionsController < ApplicationController
  # GET /?q=... – a GET form keeps questions shareable as links.
  def index
    @question = params[:q].to_s.strip
    return if @question.blank?

    @answer = Answerer.new.call(@question, language: I18n.locale.to_s)
  rescue RubyLLM::Error => e
    @error = t(".error", message: e.message)
  end
end
