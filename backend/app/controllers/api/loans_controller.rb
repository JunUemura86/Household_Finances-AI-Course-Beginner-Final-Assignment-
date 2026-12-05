# ローン（SC-11 ローン一覧・SC-12 ローンの詳細・登録・編集、D-4 3-8・4-7）
# - API-51 GET    /api/loans      ローンの一覧（残高・進み具合・完済予定）と、返済中のローンの残高の合計
# - API-52 GET    /api/loans/:id  ローン1件の、4つのタブの中身（借入条件・概要・金利・上書き・繰上返済・返済予定表）
# - API-53 POST   /api/loans      ローンを作る（起点の月の金利 rate も一緒に送る）
# - API-54 PATCH  /api/loans/:id  借入条件を直す
# - API-55 DELETE /api/loans/:id  ローンを消す（金利・上書き・繰上返済・固定費も一緒に消える）
# - API-65 GET    /api/loans/:id/simulation?amount=1000000&month=2027-04  繰上返済の試算（保存しない）
# 返済予定表の計算は LoanScheduleCalculator だけで行う（D-6 4-1）。保存するたびに、モデルが固定費を合わせる
class Api::LoansController < ApplicationController
  include LoanJson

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

  # API-65：今月から完済予定の月までの間に、毎月分を繰上返済したらどうなるかを、2つの型で計算する（D-6 4-7）
  # 変動金利は、今の金利がずっと続くと仮定する（D-4 4-8）
  def simulation
    loan = Loan.find(params[:id])
    month = month_to_date(params[:month])
    amount = Integer(params[:amount].to_s, 10, exception: false)
    return render_field_error("amount", "金額を数字で入力してください") unless amount&.positive?

    current = loan.calculator
    this_month = Date.current.beginning_of_month
    unless month && current.payoff_month && month.between?(this_month, current.payoff_month)
      return render_field_error("month", "時期は、今月から完済予定の月までの間で選んでください")
    end
    if amount >= current.balance_after(month)
      return render_field_error("amount", "金額が残高を超えています")
    end

    render json: { loan_id: loan.id, amount:, month: month_text(month),
                   current: simulation_result(current, current, month),
                   shorten: simulation_result(current, simulated(loan, month, amount, "shorten"), month),
                   reduce: simulation_result(current, simulated(loan, month, amount, "reduce"), month) }
  end

  private

  # 年月は "2026-11" の形で受け取り、その月の1日の日付にする（D-4 1-2、D-5 1-2）
  def loan_params
    data = params.permit(*(LOAN_FIELDS - [ :id ]), *LOAN_MONTH_FIELDS)
    LOAN_MONTH_FIELDS.each { |key| data[key] = month_to_date(data[key]) if data.key?(key) }
    data
  end

  # 仮の繰上返済を入れた計算（保存しない）
  def simulated(loan, month, amount, prepay_type)
    extra = LoanScheduleCalculator::Prepayment.new(paid_month: month, amount:, prepay_type:, target: "monthly")
    LoanScheduleCalculator.new(loan, extra_prepayments: [ extra ])
  end

  # 減る利息・完済の月・繰上返済したあとの毎月の返済額（繰上返済した月の次の月の、毎月分の返済額）
  def simulation_result(current, calculator, month)
    next_row = calculator.schedule.find { |row| row.month > month && row.monthly_payment.positive? }
    { interest_saved: current.total_interest - calculator.total_interest,
      payoff_month: month_text(calculator.payoff_month),
      monthly_payment: next_row&.monthly_payment || 0 }
  end
end
