# T-11 収支の費目（1件の収支に費目を複数付ける）
# 費目ごとの金額の分け方（均等に分ける・最初の費目は残り）は、段階5（収支の API）で作る
class TransactionItem < ApplicationRecord
  # 「transaction」は Rails がすでに使っている名前なので、parent_transaction という名前にする
  belongs_to :parent_transaction, class_name: "Transaction", foreign_key: :transaction_id,
                                  inverse_of: :transaction_items
  belongs_to :category

  validates :amount, numericality: { only_integer: true }, allow_nil: true
  validates :sort_order, presence: true, numericality: { only_integer: true }
  # 同じ収支に同じ費目は1つだけ（データベースの一意制約と二重に守る）
  validates :category_id, uniqueness: { scope: :transaction_id }, if: :transaction_id?
end
