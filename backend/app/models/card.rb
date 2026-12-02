# T-03 カード
class Card < ApplicationRecord
  belongs_to :member
  belongs_to :debit_account, class_name: "Account"
  has_many :transactions
  has_many :csv_imports
  has_many :insurances, foreign_key: :payment_card_id

  # カード会社はコードで持つ（D-5 2-1）。今は楽天カードだけ
  # validate: true で、決まっていないコードは例外ではなく入力の間違いとして扱う
  enum :company, { rakuten: "rakuten" }, validate: true

  validates :label, presence: true, length: { maximum: 255 }
  validates :is_active, inclusion: { in: [ true, false ] }
end
