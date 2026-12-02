# T-01 members（名義）D-5 3-1
class CreateMembers < ActiveRecord::Migration[8.1]
  def change
    create_table :members do |t|
      t.string :name, null: false
      t.integer :sort_order, null: false

      t.timestamps
    end
  end
end
