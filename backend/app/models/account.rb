# T-02 口座
# 消すときの「使われていれば非表示」（D-4 3-11）は、段階4（設定の API）で作る
class Account < ApplicationRecord
  belongs_to :member
  has_many :cards, foreign_key: :debit_account_id
  has_many :balances
  has_many :transactions
  has_many :recurrings
  has_many :loans
  has_many :insurances, foreign_key: :payment_account_id

  validates :bank_name, presence: true, length: { maximum: 255 }
  validates :label, presence: true, length: { maximum: 255 }
  validates :is_active, inclusion: { in: [ true, false ] }
  validates :sort_order, presence: true, numericality: { only_integer: true }
end
