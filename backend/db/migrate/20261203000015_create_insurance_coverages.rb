# T-14 insurance_coverages（保障内容）D-5 4-1
class CreateInsuranceCoverages < ActiveRecord::Migration[8.1]
  def change
    create_table :insurance_coverages do |t|
      t.references :insurance, null: false, foreign_key: true
      t.string :name, null: false
      t.integer :amount
      # 金額の単位は自由に書ける文字（コードにしない：D-5 2-1）
      t.string :unit
      t.string :note
      t.integer :sort_order, null: false

      t.timestamps
    end
  end
end
