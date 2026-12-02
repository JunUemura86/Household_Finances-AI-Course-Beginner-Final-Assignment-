# T-01 名義（夫・妻）
class Member < ApplicationRecord
  has_many :accounts
  has_many :cards

  validates :name, presence: true, length: { maximum: 255 }
  validates :sort_order, presence: true, numericality: { only_integer: true }
end
