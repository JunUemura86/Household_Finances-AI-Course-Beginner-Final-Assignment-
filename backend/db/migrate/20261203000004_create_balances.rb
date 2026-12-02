# T-04 balances（月末残高）D-5 3-1
class CreateBalances < ActiveRecord::Migration[8.1]
  def change
    create_table :balances do |t|
      t.references :account, null: false, foreign_key: true
      # 年月は、その月の1日の日付で持つ（D-5 1-2）
      t.date :balance_month, null: false
      t.integer :amount, null: false

      t.timestamps
    end

    # 同じ口座・同じ月の残高は1つだけ
    add_index :balances, [ :account_id, :balance_month ], unique: true
  end
end
