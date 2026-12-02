# T-13 insurances（保険）D-5 4-1
class CreateInsurances < ActiveRecord::Migration[8.1]
  def change
    create_table :insurances do |t|
      t.references :insurance_type, null: false, foreign_key: true
      t.string :company, null: false
      t.string :product_name, null: false
      t.references :contractor_member, null: false, foreign_key: { to_table: :members }
      t.string :insured_name, null: false
      t.string :beneficiary_name
      t.text :purpose, null: false
      t.string :coverage_period
      t.date :start_date, null: false
      t.date :renewal_date
      t.date :maturity_date
      t.integer :premium, null: false
      # 0＝一括払い済み
      t.integer :premium_cycle_months, null: false
      t.references :payment_account, foreign_key: { to_table: :accounts }
      # 引き落とし日。口座から払うときだけ入れる
      t.integer :pay_day
      t.references :payment_card, foreign_key: { to_table: :cards }
      t.text :memo
      t.boolean :is_active, null: false, default: true

      t.timestamps
    end
  end
end
