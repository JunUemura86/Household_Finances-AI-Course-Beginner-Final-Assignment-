# T-05 費目
# 消すときの「使われていれば非表示」（D-4 3-11）は、段階4（設定の API）で作る
class Category < ApplicationRecord
  has_many :category_rules
  has_many :transaction_items
  has_many :budgets
  has_many :recurrings

  # 収入か支出か（D-5 2-1）
  enum :kind, { income: "income", expense: "expense" }, validate: true

  validates :name, presence: true, length: { maximum: 255 }
  validates :is_active, inclusion: { in: [ true, false ] }
  validates :sort_order, presence: true, numericality: { only_integer: true }
end
