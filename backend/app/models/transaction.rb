# T-07 収支
class Transaction < ApplicationRecord
  belongs_to :account, optional: true
  belongs_to :card, optional: true
  belongs_to :csv_import, optional: true
  belongs_to :recurring, optional: true

  # 収支の費目（T-11）。「transaction」は Rails がすでに使っている名前なので、
  # 費目の側からは parent_transaction という名前でたどる
  has_many :transaction_items, -> { order(:sort_order) },
           inverse_of: :parent_transaction, dependent: :destroy

  # 収入か支出か・記録のしかた（D-5 2-1）
  enum :kind, { income: "income", expense: "expense" }, validate: true
  # 「recurring」は固定費へのつながりと名前が重なるので、source_recurring? のように頭に source_ を付ける
  enum :source, { manual: "manual", csv: "csv", recurring: "recurring" }, prefix: true, validate: true

  validates :date, presence: true
  validates :amount, presence: true, numericality: { only_integer: true } # 返金はマイナスの支出
  validates :payee, length: { maximum: 255 }
  # 費目は必ず1つ以上（要件定義書 T-07）
  validates :transaction_items, presence: { message: :required }
  # 同じ固定費・同じ日付の収支は1つだけ（データベースの一意制約と二重に守る）
  validates :date, uniqueness: { scope: :recurring_id }, if: :recurring_id?
  validate :account_xor_card

  private

  # 口座とカードは、どちらか一方だけを入れる（D-5 3-4）
  def account_xor_card
    return if account_id.present? ^ card_id.present?

    errors.add(:base, :account_xor_card)
  end
end
