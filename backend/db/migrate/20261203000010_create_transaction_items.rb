# T-11 transaction_items（収支の費目）D-5 3-2
class CreateTransactionItems < ActiveRecord::Migration[8.1]
  def change
    create_table :transaction_items do |t|
      # 下の一意制約の先頭が transaction_id なので、ここではインデックスを作らない
      t.references :transaction, null: false, foreign_key: true, index: false
      t.references :category, null: false, foreign_key: true
      # 空なら均等に分ける
      t.integer :amount
      t.integer :sort_order, null: false

      t.timestamps
    end

    # 同じ収支に同じ費目は1つだけ
    add_index :transaction_items, [ :transaction_id, :category_id ], unique: true
  end
end
