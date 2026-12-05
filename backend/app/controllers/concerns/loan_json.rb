# ローンの返事の形（D-4 4-7）。ローン・金利・上書き・繰上返済の窓口で共通に使う
# 金利・上書き・繰上返済を登録・修正・削除したときも、計算し直した API-52 と同じ形を返す（画面がそのまま表示できるように）
module LoanJson
  extend ActiveSupport::Concern

  LOAN_FIELDS = %i[id member_id account_id label loan_type lender original_principal base_balance base_bonus_balance
                   repayment_method rate_type five_year_rule pay_day bonus_month_1 bonus_month_2 is_active].freeze
  LOAN_MONTH_FIELDS = %i[final_month base_month next_review_month].freeze

  private

  # 年月は "2026-11" の形でやり取りする（D-4 1-2）。受け取ったら、その月の1日の日付にする（D-5 1-2）
  def month_to_date(value)
    Date.strptime(value.to_s, "%Y-%m") if value.to_s.match?(ApplicationController::MONTH_FORMAT)
  end

  def month_text(date) = date&.strftime("%Y-%m")

  # 借入条件（T-17 の項目）と、名義人の名前・返済口座の呼び名
  def loan_json(loan)
    loan.as_json(only: LOAN_FIELDS).merge(
      LOAN_MONTH_FIELDS.to_h { |key| [ key, month_text(loan.public_send(key)) ] },
      member_name: loan.member.name, account_label: "#{loan.account.bank_name} #{loan.account.label}"
    )
  end

  # API-52：4つのタブの中身（D-4 4-7）
  def detail_json(loan)
    loan_json(loan).merge(
      summary: loan.summary,
      rates: loan.loan_rates.map { |r| { id: r.id, start_month: month_text(r.start_month), rate: r.rate.to_f } },
      overrides: loan.loan_overrides.map do |o|
        { id: o.id, start_month: month_text(o.start_month), monthly_amount: o.monthly_amount, bonus_amount: o.bonus_amount }
      end,
      prepayments: loan.loan_prepayments.map do |p|
        { id: p.id, paid_month: month_text(p.paid_month), amount: p.amount, prepay_type: p.prepay_type,
          target: p.target, memo: p.memo.to_s }
      end,
      schedule: loan.calculator.schedule.map do |row|
        row.to_h.slice(:rate, :payment, :principal, :interest, :unpaid_interest, :balance, :is_bonus_month,
                       :is_overridden).merge(month: month_text(row.month))
      end
    )
  end
end
