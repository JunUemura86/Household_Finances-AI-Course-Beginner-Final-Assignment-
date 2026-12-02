# T-07 transactions（収支）D-5 3-2
class CreateTransactions < ActiveRecord::Migration[8.1]
  def change
    create_table :transactions do |t|
      # 月ごとの一覧を速く出すため、インデックスを付ける（D-5 3-3）
      t.date :date, null: false, index: true
      t.string :kind, limit: 20, null: false
      t.integer :amount, null: false
      t.string :payee
      t.references :account, foreign_key: true
      t.references :card, foreign_key: true
      t.text :memo
      t.string :source, limit: 20, null: false
      t.references :csv_import, foreign_key: true
      # 固定費を消したら、データベースが自動で空にする（ON DELETE SET NULL）
      # 下の一意制約の先頭が recurring_id なので、ここではインデックスを作らない
      t.references :recurring, foreign_key: { on_delete: :nullify }, index: false

      t.timestamps
    end

    # 同じ固定費・同じ日付の収支は1つだけ。recurring_id が空のもの（手入力・CSV）は対象外
    add_index :transactions, [ :recurring_id, :date ], unique: true
  end
end
