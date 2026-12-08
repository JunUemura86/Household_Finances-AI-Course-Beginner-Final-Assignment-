# T-17 ローン
# 返済予定表は保存せず、表示するたびに T-17〜T-20 から計算する（D-6 4）
class Loan < ApplicationRecord
  belongs_to :member
  belongs_to :account

  # 固定費の費目の名前（ローンの種類ごと：D-6 2-1）
  CATEGORY_NAMES = { "housing" => "住宅ローン返済", "car" => "カーローン返済", "other" => "その他" }.freeze

  # 作るときに受け取る、起点の月の金利（T-18 の最初の1行になる：T-17）
  attribute :initial_rate, :decimal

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
            presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 0, allow_nil: true }
  validates :final_month, :base_month, presence: true
  validates :pay_day, presence: true,
                      numericality: { only_integer: true, greater_than_or_equal_to: 1, less_than_or_equal_to: 31,
                                      allow_nil: true }
  validates :bonus_month_1, :bonus_month_2,
            numericality: { only_integer: true, greater_than_or_equal_to: 1, less_than_or_equal_to: 12 }, allow_nil: true
  validates :five_year_rule, :is_active, inclusion: { in: [ true, false ] }
  validate :final_month_must_not_be_before_base_month
  validate :five_year_rule_conditions
  validate :car_repayment_method
  validate :bonus_months_required_for_bonus_balance
  validate :account_must_be_active
  validates :initial_rate, presence: true, on: :create
  validates :initial_rate, numericality: { greater_than_or_equal_to: 0, less_than: 100 }, allow_nil: true, on: :create
  validate :loan_category_must_exist, if: :is_active

  # 作るときは、起点の月の金利を最初の1行として登録する
  before_create :build_initial_rate
  # 保存したら、固定費を合わせる（D-4 3-10、D-6 2-1）。ローンの保存と同じひとまとまりで行う
  after_save :sync_recurring!

  # 返済予定表の計算（D-6 4）。金利・上書き・繰上返済を変えたら、新しく作り直す
  def calculator
    @calculator ||= LoanScheduleCalculator.new(self)
  end

  def reset_calculator
    @calculator = nil
  end

  # 概要（API-52 の summary、一覧 API-51 の残高・進み具合・完済予定）
  # - balance：今月の返済が終わったあとの残高
  # - progress_rate：返済の進み具合（％、小数は切り捨て）
  def summary(today: Date.current)
    month = today.beginning_of_month
    balance = calculator.balance_after(month)
    progress = original_principal.to_i.positive? ? ((original_principal - balance) * 100 / original_principal).floor : 0
    row = calculator.row_for(month)
    { balance:, progress_rate: progress.clamp(0, 100), current_rate: calculator.rate_at(month).to_f,
      payoff_month: calculator.payoff_month&.strftime("%Y-%m"),
      this_month: row && { month: row.month.strftime("%Y-%m"), payment: row.payment, principal: row.principal,
                           interest: row.interest } }
  end

  private

  def final_month_must_not_be_before_base_month
    return if final_month.blank? || base_month.blank?

    errors.add(:final_month, :before_base_month) if final_month < base_month
  end

  # ボーナス分の残高があるときは、ボーナス返済月が必要（計算できないため）
  def bonus_months_required_for_bonus_balance
    return unless base_bonus_balance.to_i.positive? && bonus_month_1.blank? && bonus_month_2.blank?

    errors.add(:bonus_month_1, :required_for_bonus)
  end

  # 新しく選ぶ返済口座は、使用中のものだけ。すでに付いている非表示の口座は、そのまま残せる
  def account_must_be_active
    errors.add(:account, :inactive) if account && account_id_changed? && !account.is_active
  end

  # 固定費に使う費目。すでに固定費があれば、今付いている費目を使い続ける（設定で名前を変えても止まらないように）
  # 新しく作るときは、ローンの種類に合った名前の使用中の支出の費目（住宅＝住宅ローン返済 など）
  def loan_category
    current = recurring&.category
    return current if current&.is_active

    Category.active.expense.find_by(name: CATEGORY_NAMES[loan_type])
  end

  def loan_category_must_exist
    return if loan_type.blank? || loan_category

    errors.add(:base, :loan_category_missing, name: CATEGORY_NAMES[loan_type])
  end

  def build_initial_rate
    loan_rates.build(start_month: base_month, rate: initial_rate)
  end

  # 固定費を合わせる。返済中なら作る・直す（金額は空：その月の返済予定額を使う）。返済中でなければ消す
  def sync_recurring!
    unless is_active
      recurring&.destroy!
      association(:recurring).reset # 消した固定費を覚えたままにしない
      return
    end

    target = recurring || build_recurring
    target.update!(name: label, amount: nil, category: loan_category, account_id:, cycle_months: 1, pay_day:,
                   start_month: base_month.next_month, end_month: nil)
  end

  # 5年ルール・125%ルールは、変動金利・元利均等のときだけ使う。使うときは、次に返済額を見直す月が必須
  # カーローンでは使わない（住宅ローンの決まりのため）
  def five_year_rule_conditions
    return unless five_year_rule

    if car?
      errors.add(:five_year_rule, :not_for_car)
    elsif !(variable? && equal_payment?)
      errors.add(:five_year_rule, :not_applicable)
    end
    errors.add(:next_review_month, :blank) if next_review_month.blank?
  end

  # カーローンの返済方法は、元利均等だけ（画面でも選ばせない）
  def car_repayment_method
    errors.add(:repayment_method, :not_for_car) if car? && equal_principal?
  end
end
