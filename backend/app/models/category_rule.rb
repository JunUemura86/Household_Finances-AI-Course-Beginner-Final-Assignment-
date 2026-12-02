# T-06 振り分けルール（支出先にキーワードが含まれていたら、その費目にする）
class CategoryRule < ApplicationRecord
  belongs_to :category

  validates :keyword, presence: true, length: { maximum: 255 }, uniqueness: true
end
