# T-05 categories（費目）D-5 3-2
class CreateCategories < ActiveRecord::Migration[8.1]
  def change
    create_table :categories do |t|
      t.string :name, null: false
      # 収入か支出かはコードで持つ（D-5 2-1）
      t.string :kind, limit: 20, null: false
      t.boolean :is_active, null: false, default: true
      t.integer :sort_order, null: false

      t.timestamps
    end
  end
end
