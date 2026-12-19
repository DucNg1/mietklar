RubyLLM.configure do |config|
  config.openai_api_key = ENV["OPENAI_API_KEY"]
  config.anthropic_api_key = ENV["ANTHROPIC_API_KEY"]
  config.default_model = ENV["LLM_MODEL"] if ENV["LLM_MODEL"].present?
  config.default_embedding_model = Rails.configuration.x.rag.embedding_model
end
