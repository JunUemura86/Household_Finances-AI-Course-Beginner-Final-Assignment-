# T-19 loan_overrides（返済額の上書き）D-5 4-2
class CreateLoanOverrides < ActiveRecord::Migration[8.1]
  def change
    create_table :loan_overrides do |t|
      # 下の一意制約の先頭が loan_id なので、ここではインデックスを作らない
      t.references :loan, null: false, foreign_key: true, index: false
      t.date :start_month, null: false
      t.integer :monthly_amount, null: false
      t.integer :bonus_amount

      t.timestamps
    end

    # 同じローンの同じ月に、上書きは1つだけ
    add_index :loan_overrides, [ :loan_id, :start_month ], unique: true
  end
end
