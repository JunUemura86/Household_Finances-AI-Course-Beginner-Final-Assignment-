# T-18 loan_rates（金利の変更履歴）D-5 4-2
class CreateLoanRates < ActiveRecord::Migration[8.1]
  def change
    create_table :loan_rates do |t|
      # 下の一意制約の先頭が loan_id なので、ここではインデックスを作らない
      t.references :loan, null: false, foreign_key: true, index: false
      t.date :start_month, null: false
      # 年利（％）。小数点以下3桁まで、誤差なく持つ（D-5 1-1）
      t.decimal :rate, precision: 6, scale: 3, null: false

      t.timestamps
    end

    # 同じローンの同じ月に、金利は1つだけ
    add_index :loan_rates, [ :loan_id, :start_month ], unique: true
  end
end
