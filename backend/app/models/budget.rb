# T-09 予算（家族全体で1つ）
class Budget < ApplicationRecord
  belongs_to :category

  # 年月は、その月の1日の日付で持つ（D-5 1-2）。空なら「毎月の金額」
  normalizes :target_month, with: ->(date) { date.beginning_of_month }

  validates :amount, presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  # 同じ費目・同じ月の予算は1つだけ。「毎月の予算」（空）どうしもここで止める（D-5 3-4）
  validates :target_month, uniqueness: { scope: :category_id }
  validate :category_must_be_expense

  private

  # 予算は支出の費目だけ（要件定義書 T-09）
  def category_must_be_expense
    errors.add(:category, :must_be_expense) if category && !category.expense?
  end
end
