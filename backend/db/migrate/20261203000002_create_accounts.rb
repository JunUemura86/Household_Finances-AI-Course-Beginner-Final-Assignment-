# T-02 accounts（口座）D-5 3-1
class CreateAccounts < ActiveRecord::Migration[8.1]
  def change
    create_table :accounts do |t|
      t.references :member, null: false, foreign_key: true
      t.string :bank_name, null: false
      t.string :label, null: false
      t.boolean :is_active, null: false, default: true
      t.integer :sort_order, null: false

      t.timestamps
    end
  end
end
