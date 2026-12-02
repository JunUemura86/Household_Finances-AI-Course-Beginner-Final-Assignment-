# T-09 budgets（予算）D-5 3-2
class CreateBudgets < ActiveRecord::Migration[8.1]
  def change
    create_table :budgets do |t|
      # 下の一意制約の先頭が category_id なので、ここではインデックスを作らない
      t.references :category, null: false, foreign_key: true, index: false
      # 空なら毎月の金額。年月は、その月の1日の日付で持つ（D-5 1-2）
      t.date :target_month
      t.integer :amount, null: false

      t.timestamps
    end

    # 同じ費目・同じ月の予算は1つだけ。
    # 「毎月の予算」（target_month が空）どうしは MySQL が重複とみなさないので、アプリで確かめる（D-5 3-4）
    add_index :budgets, [ :category_id, :target_month ], unique: true
  end
end
