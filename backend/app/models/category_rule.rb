# T-06 振り分けルール（支出先にキーワードが含まれていたら、その費目にする）
class CategoryRule < ApplicationRecord
  belongs_to :category

  # 前後の空白は取り除いて保存する
  normalizes :keyword, with: ->(value) { value.strip }

  validates :keyword, presence: true, length: { maximum: 255 }, uniqueness: true
end
