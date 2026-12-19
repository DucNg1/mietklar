class CreateChunks < ActiveRecord::Migration[8.1]
  def change
    enable_extension "vector"

    create_table :chunks do |t|
      t.string :source, null: false          # e.g. "BGB"
      t.string :paragraph, null: false       # e.g. "§ 551"
      t.string :title                        # heading of the paragraph
      t.text :content, null: false
      t.integer :position, null: false, default: 0
      t.string :strategy, null: false        # chunking strategy, compared in the eval
      t.column :embedding, :vector, limit: 1536
      t.timestamps
    end

    add_index :chunks, [ :source, :strategy ]
    add_index :chunks, :embedding, using: :hnsw, opclass: :vector_cosine_ops
  end
end
