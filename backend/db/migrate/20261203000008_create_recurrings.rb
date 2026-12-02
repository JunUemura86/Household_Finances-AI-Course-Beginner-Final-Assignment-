# T-10 recurrings（固定費）D-5 3-2
# T-07 収支から指されるので、収支より先に作る
# 保険・ローンとのつながり（insurance_id・loan_id）は、保険・ローンのテーブルを作るときに足す
class CreateRecurrings < ActiveRecord::Migration[8.1]
  def change
    create_table :recurrings do |t|
      t.string :name, null: false
      # ローンから作られた固定費は空（その月の返済予定額を使う）
      t.integer :amount
      t.references :category, null: false, foreign_key: true
      t.references :account, null: false, foreign_key: true
      t.integer :cycle_months, null: false
      t.integer :pay_day, null: false
      # 年月は、その月の1日の日付で持つ（D-5 1-2）
      t.date :start_month, null: false
      t.date :end_month
      # どの日まで記録したか（D-6 2-1）
      t.date :recorded_through, null: false
      t.boolean :is_active, null: false, default: true

      t.timestamps
    end
  end
end
