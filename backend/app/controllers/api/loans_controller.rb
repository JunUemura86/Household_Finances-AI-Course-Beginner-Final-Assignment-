# ローン（SC-11 ローン一覧・SC-12 ローンの詳細・登録・編集、D-4 3-8・4-7）
# - API-51 GET    /api/loans      ローンの一覧（残高・進み具合・完済予定）と、返済中のローンの残高の合計
# - API-52 GET    /api/loans/:id  ローン1件の、4つのタブの中身（借入条件・概要・金利・上書き・繰上返済・返済予定表）
# - API-53 POST   /api/loans      ローンを作る（起点の月の金利 rate も一緒に送る）
# - API-54 PATCH  /api/loans/:id  借入条件を直す
# - API-55 DELETE /api/loans/:id  ローンを消す（金利・上書き・繰上返済・固定費も一緒に消える）
# 返済予定表の計算は LoanScheduleCalculator だけで行う（D-6 4-1）。保存するたびに、モデルが固定費を合わせる
class Api::LoansController < ApplicationController
  FIELDS = %i[id member_id account_id label loan_type lender original_principal base_balance base_bonus_balance
              repayment_method rate_type five_year_rule pay_day bonus_month_1 bonus_month_2 is_active].freeze
  MONTH_FIELDS = %i[final_month base_month next_review_month].freeze

  def index
    loans = Loan.includes(:member, :account, :loan_rates, :loan_overrides, :loan_prepayments)
                .order(is_active: :desc, id: :asc)
    rows = loans.map { |loan| loan_json(loan).merge(loan.summary.slice(:balance, :progress_rate, :payoff_month)) }
    # as_json で作った項目は文字の名前（"is_active"）になる
    render json: { total_balance: rows.select { |row| row["is_active"] }.sum { |row| row[:balance] }, loans: rows }
  end

  def show
    render json: detail_json(Loan.find(params[:id]))
  end

  def create
    loan = Loan.create!(loan_params.merge(initial_rate: params[:rate]))
    render json: detail_json(loan), status: :created
  end

  def update
    loan = Loan.find(params[:id])
    loan.update!(loan_params)
    render json: detail_json(loan.reload)
  end

  def destroy
    Loan.find(params[:id]).destroy!
    head :no_content
  end

  private

  # 年月は "2026-11" の形で受け取り、その月の1日の日付にする（D-4 1-2、D-5 1-2）
  def loan_params
    data = params.permit(*(FIELDS - [ :id ]), *MONTH_FIELDS)
    MONTH_FIELDS.each { |key| data[key] = month_to_date(data[key]) if data.key?(key) }
    data
  end

  def month_to_date(value)
    Date.strptime(value.to_s, "%Y-%m") if value.to_s.match?(MONTH_FORMAT)
  end

  def month_text(date) = date&.strftime("%Y-%m")

  # 借入条件（T-17 の項目）と、名義人の名前・返済口座の呼び名
  def loan_json(loan)
    loan.as_json(only: FIELDS).merge(
      MONTH_FIELDS.to_h { |key| [ key, month_text(loan.public_send(key)) ] },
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
