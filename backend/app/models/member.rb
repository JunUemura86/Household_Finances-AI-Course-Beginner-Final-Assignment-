# T-01 名義（夫・妻）
class Member < ApplicationRecord
  has_many :accounts
  has_many :cards
  has_many :loans
  has_many :insurances, foreign_key: :contractor_member_id

  validates :name, presence: true, length: { maximum: 255 }
  validates :sort_order, presence: true, numericality: { only_integer: true }
end
