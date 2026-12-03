# T-03 カード
class Card < ApplicationRecord
  include Hideable

  belongs_to :member
  belongs_to :debit_account, class_name: "Account"
  has_many :transactions
  has_many :csv_imports
  has_many :insurances, foreign_key: :payment_card_id

  # 消すときに「使われているか」を確かめる先（D-4 3-11）
  HIDEABLE_USES = %i[transactions csv_imports insurances].freeze

  # カード会社はコードで持つ（D-5 2-1）。今は楽天カードだけ
  # validate: true で、決まっていないコードは例外ではなく入力の間違いとして扱う
  enum :company, { rakuten: "rakuten" }, validate: true

  # 前後の空白は取り除いて保存する
  normalizes :label, with: ->(value) { value.strip }

  validates :label, presence: true, length: { maximum: 255 }
  validates :is_active, inclusion: { in: [ true, false ] }
end
