# T-12 insurance_types（保険の種類）D-5 4-1
class CreateInsuranceTypes < ActiveRecord::Migration[8.1]
  def change
    create_table :insurance_types do |t|
      t.string :name, null: false
      t.boolean :is_active, null: false, default: true
      t.integer :sort_order, null: false

      t.timestamps
    end
  end
end
