# T-02 口座
class Account < ApplicationRecord
  include Hideable

  belongs_to :member
  has_many :cards, foreign_key: :debit_account_id
  has_many :balances
  has_many :transactions
  has_many :recurrings
  has_many :loans
  has_many :insurances, foreign_key: :payment_account_id

  # 消すときに「使われているか」を確かめる先（D-4 3-11）。非表示のカードの引き落とし口座も含む
  HIDEABLE_USES = %i[cards balances transactions recurrings loans insurances].freeze

  # 前後の空白は取り除いて保存する
  normalizes :bank_name, :label, with: ->(value) { value.strip }

  validates :bank_name, presence: true, length: { maximum: 255 }
  validates :label, presence: true, length: { maximum: 255 }
  validates :is_active, inclusion: { in: [ true, false ] }
  validates :sort_order, presence: true, numericality: { only_integer: true }

  # 新しく作るときは、並び順を一番うしろにする
  before_validation :set_last_sort_order, on: :create

  private

  def set_last_sort_order
    self.sort_order ||= (Account.maximum(:sort_order) || 0) + 1
  end
end
