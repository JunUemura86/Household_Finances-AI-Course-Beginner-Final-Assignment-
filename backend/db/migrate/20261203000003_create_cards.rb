# T-03 cards（カード）D-5 3-1
class CreateCards < ActiveRecord::Migration[8.1]
  def change
    create_table :cards do |t|
      t.references :member, null: false, foreign_key: true
      # カード会社はコードで持つ（D-5 2-1）
      t.string :company, limit: 20, null: false
      t.string :label, null: false
      t.references :debit_account, null: false, foreign_key: { to_table: :accounts }
      t.boolean :is_active, null: false, default: true

      t.timestamps
    end
  end
end
