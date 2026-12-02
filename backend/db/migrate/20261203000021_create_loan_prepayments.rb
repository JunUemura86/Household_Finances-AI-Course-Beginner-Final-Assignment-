# T-20 loan_prepayments（実際の繰上返済）D-5 4-2
# 同じ月に「毎月分」と「ボーナス分」の両方を繰上返済することもあるので、一意制約は付けない
class CreateLoanPrepayments < ActiveRecord::Migration[8.1]
  def change
    create_table :loan_prepayments do |t|
      t.references :loan, null: false, foreign_key: true
      t.date :paid_month, null: false
      t.integer :amount, null: false
      t.string :prepay_type, limit: 20, null: false
      t.string :target, limit: 20, null: false
      t.text :memo

      t.timestamps
    end
  end
end
