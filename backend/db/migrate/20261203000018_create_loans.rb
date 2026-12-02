# T-17 loans（ローン）D-5 4-2
class CreateLoans < ActiveRecord::Migration[8.1]
  def change
    create_table :loans do |t|
      t.references :member, null: false, foreign_key: true
      t.references :account, null: false, foreign_key: true
      t.string :label, null: false
      t.string :loan_type, limit: 20, null: false
      t.string :lender, null: false
      t.integer :original_principal, null: false
      # 年月は、その月の1日の日付で持つ（D-5 1-2）
      t.date :final_month, null: false
      t.date :base_month, null: false
      t.integer :base_balance, null: false
      t.integer :base_bonus_balance, null: false, default: 0
      t.string :repayment_method, limit: 20, null: false
      t.string :rate_type, limit: 20, null: false
      t.boolean :five_year_rule, null: false, default: false
      # 5年ルールありのときだけ入れる（D-6 4-5）
      t.date :next_review_month
      t.integer :pay_day, null: false
      t.integer :bonus_month_1
      t.integer :bonus_month_2
      t.boolean :is_active, null: false, default: true

      t.timestamps
    end
  end
end
