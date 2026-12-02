# T-08 csv_imports（取り込み履歴）D-5 3-2
# T-07 収支から指されるので、収支より先に作る
class CreateCsvImports < ActiveRecord::Migration[8.1]
  def change
    create_table :csv_imports do |t|
      t.references :card, null: false, foreign_key: true
      t.string :file_name, null: false
      t.datetime :imported_at, null: false
      t.integer :row_count, null: false
      t.integer :skipped_count, null: false

      t.timestamps
    end
  end
end
