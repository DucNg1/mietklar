class Chunk < ApplicationRecord
  has_neighbors :embedding

  validates :source, :paragraph, :content, :strategy, presence: true

  scope :with_strategy, ->(strategy) { where(strategy: strategy) }

  # "§ 551 BGB"
  def citation
    "#{paragraph} #{source}"
  end
end
