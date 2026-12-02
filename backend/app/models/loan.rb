# T-17 ローン
# 返済予定表は保存せず、表示するたびに T-17〜T-20 から計算する（D-6 4）
class Loan < ApplicationRecord
  belongs_to :member
  belongs_to :account

  # ローンを消すときに一緒に消すもの（D-5 4-4）
  has_many :loan_rates, -> { order(:start_month) }, dependent: :destroy
  has_many :loan_overrides, -> { order(:start_month) }, dependent: :destroy
  has_many :loan_prepayments, -> { order(:paid_month) }, dependent: :destroy
  has_one :recurring, dependent: :destroy

  # ローンの種類・返済方法・金利のタイプ（D-5 2-1）
  enum :loan_type, { housing: "housing", car: "car", other: "other" }, validate: true
  enum :repayment_method, { equal_payment: "equal_payment", equal_principal: "equal_principal" }, validate: true
  enum :rate_type, { fixed: "fixed", variable: "variable" }, validate: true

  # 年月は、その月の1日の日付で持つ（D-5 1-2）
  normalizes :final_month, :base_month, :next_review_month, with: ->(date) { date.beginning_of_month }

  validates :label, :lender, presence: true, length: { maximum: 255 }
  validates :original_principal, :base_balance, :base_bonus_balance,
            presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :final_month, :base_month, presence: true
  validates :pay_day, presence: true,
                      numericality: { only_integer: true, greater_than_or_equal_to: 1, less_than_or_equal_to: 31 }
  validates :bonus_month_1, :bonus_month_2,
            numericality: { only_integer: true, greater_than_or_equal_to: 1, less_than_or_equal_to: 12 }, allow_nil: true
  validates :five_year_rule, :is_active, inclusion: { in: [ true, false ] }
  validate :final_month_must_not_be_before_base_month
  validate :five_year_rule_conditions

  private

  def final_month_must_not_be_before_base_month
    return if final_month.blank? || base_month.blank?

    errors.add(:final_month, :before_base_month) if final_month < base_month
  end

  # 5年ルール・125%ルールは、変動金利・元利均等のときだけ使う。使うときは、次に返済額を見直す月が必須
  def five_year_rule_conditions
    return unless five_year_rule

    errors.add(:five_year_rule, :not_applicable) unless variable? && equal_payment?
    errors.add(:next_review_month, :blank) if next_review_month.blank?
  end
end
