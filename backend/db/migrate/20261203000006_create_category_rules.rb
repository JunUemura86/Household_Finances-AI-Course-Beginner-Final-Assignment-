# T-06 category_rules（振り分けルール）D-5 3-2
class CreateCategoryRules < ActiveRecord::Migration[8.1]
  def change
    create_table :category_rules do |t|
      t.string :keyword, null: false
      t.references :category, null: false, foreign_key: true

      t.timestamps
    end

    # 同じキーワードは1つだけ（API-06 で上書きするため）
    add_index :category_rules, :keyword, unique: true
  end
end
