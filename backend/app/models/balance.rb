# T-04 月末残高
class Balance < ApplicationRecord
  belongs_to :account

  # 年月は、その月の1日の日付で持つ（D-5 1-2）。どの日を渡されても1日に直す
  normalizes :balance_month, with: ->(date) { date.beginning_of_month }

  validates :balance_month, presence: true
  # 同じ口座・同じ月は1つだけ（データベースの一意制約と二重に守る）
  validates :balance_month, uniqueness: { scope: :account_id }
  validates :amount, presence: true, numericality: { only_integer: true }
end
