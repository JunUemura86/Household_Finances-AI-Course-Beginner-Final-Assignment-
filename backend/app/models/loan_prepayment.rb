# T-20 実際の繰上返済
class LoanPrepayment < ApplicationRecord
  belongs_to :loan

  # 型・対象（D-5 2-1）
  # 「reduce」は Rails がすでに使っている名前なので、prepay_type_reduce? のように頭に prepay_type_ を付ける
  enum :prepay_type, { shorten: "shorten", reduce: "reduce" }, prefix: true, validate: true
  enum :target, { monthly: "monthly", bonus: "bonus" }, validate: true

  normalizes :paid_month, with: ->(date) { date.beginning_of_month }

  validates :paid_month, presence: true
  validates :amount, presence: true, numericality: { only_integer: true, greater_than: 0, allow_nil: true }
end
