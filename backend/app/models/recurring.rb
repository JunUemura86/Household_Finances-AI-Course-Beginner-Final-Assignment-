# T-10 固定費（口座から引き落とされる支出を、支払い日に自動で記録する：D-6 2-1）
class Recurring < ApplicationRecord
  belongs_to :category
  belongs_to :account
  # 保険・ローンから作られたとき（1つの保険・1つのローンに固定費は1つだけ）
  belongs_to :insurance, optional: true
  belongs_to :loan, optional: true
  has_many :transactions

  # 年月は、その月の1日の日付で持つ（D-5 1-2）
  normalizes :start_month, :end_month, with: ->(date) { date.beginning_of_month }

  # 何も入れなければ、登録した日まで記録済みとする（登録より前の分を記録しないため：D-6 2-1）
  attribute :recorded_through, :date, default: -> { Date.current }

  validates :name, presence: true, length: { maximum: 255 }
  # ローンから作られた固定費は空（その月の返済予定額を使う）。それ以外は必須（要件定義書 T-10）
  validates :amount, presence: true, unless: :loan_id?
  validates :amount, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :insurance_id, uniqueness: true, allow_nil: true
  validates :loan_id, uniqueness: true, allow_nil: true
  validates :cycle_months, presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 1 }
  validates :pay_day, presence: true,
                      numericality: { only_integer: true, greater_than_or_equal_to: 1, less_than_or_equal_to: 31 }
  validates :start_month, presence: true
  validates :recorded_through, presence: true
  validates :is_active, inclusion: { in: [ true, false ] }
  validate :category_must_be_expense
  validate :end_month_must_not_be_before_start_month
  validate :selections_must_be_active

  # 保険・ローンから作られた固定費か（その保険・ローンの画面で直す：D-4 2-5）
  def linked?
    insurance_id.present? || loan_id.present?
  end

  private

  # 固定費は支出だけ（要件定義書 T-10）
  def category_must_be_expense
    errors.add(:category, :must_be_expense) if category && !category.expense?
  end

  # 新しく選ぶ費目・口座は、使用中のものだけ。すでに付いている非表示のものは、直すときもそのまま残せる
  def selections_must_be_active
    errors.add(:category, :inactive) if category && category_id_changed? && !category.is_active
    errors.add(:account, :inactive) if account && account_id_changed? && !account.is_active
  end

  def end_month_must_not_be_before_start_month
    return if start_month.blank? || end_month.blank?

    errors.add(:end_month, :before_start_month) if end_month < start_month
  end
end
