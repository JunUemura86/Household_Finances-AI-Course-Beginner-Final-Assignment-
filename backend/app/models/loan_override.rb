# T-19 返済額の上書き（銀行の金額と計算がずれたときに合わせる）
class LoanOverride < ApplicationRecord
  belongs_to :loan

  normalizes :start_month, with: ->(date) { date.beginning_of_month }

  validates :start_month, presence: true, uniqueness: { scope: :loan_id }
  validates :monthly_amount, presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 0, allow_nil: true }
  validates :bonus_amount, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
end
