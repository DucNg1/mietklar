# Turns texts into vectors. Sends batches to keep API calls (and costs) low.
class Embedder
  BATCH_SIZE = 100

  def initialize(model: Rails.configuration.x.rag.embedding_model,
                 dimensions: Rails.configuration.x.rag.embedding_dimensions)
    @model = model
    @dimensions = dimensions
  end

  def embed_one(text)
    embed_many([ text ]).first
  end

  def embed_many(texts)
    texts.each_slice(BATCH_SIZE).flat_map do |batch|
      vectors = RubyLLM.embed(batch, model: @model).vectors
      check_dimensions!(vectors.first)
      vectors
    end
  end

  private

  def check_dimensions!(vector)
    return if vector.size == @dimensions

    raise ArgumentError, "#{@model} liefert #{vector.size} Dimensionen, " \
                         "die Spalte chunks.embedding erwartet #{@dimensions}. " \
                         "Modell oder Migration anpassen."
  end
end
