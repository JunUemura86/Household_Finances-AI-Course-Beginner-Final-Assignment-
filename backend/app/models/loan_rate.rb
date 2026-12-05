# T-18 金利の変更履歴（起点の月の金利は、最初の1行として登録する）
class LoanRate < ApplicationRecord
  belongs_to :loan

  normalizes :start_month, with: ->(date) { date.beginning_of_month }

  validates :start_month, presence: true, uniqueness: { scope: :loan_id }
  # 年利（％）。例：0.475
  validates :rate, presence: true, numericality: { greater_than_or_equal_to: 0, less_than: 100, allow_nil: true }
end
