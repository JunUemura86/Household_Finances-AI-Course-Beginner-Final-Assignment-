# 月末残高（SC-08、D-4 3-3）
# - API-19 GET /api/balances?month=2026-11  使用中の口座ごとに、その月と先月の月末残高（入力欄用）
# - API-20 PUT /api/balances                入力した月末残高を、全部の口座まとめて保存する
class Api::BalancesController < ApplicationController
  rescue_from Balance::InvalidInput do |error|
    render_field_error("balances", error.message)
  end

  def show
    month = month_param or return
    render json: balances_json(month)
  end

  # 送るデータ：{ "month": "2026-11", "balances": [{ "account_id": 1, "amount": 1200000 }] }
  # 返事は、保存したあとの API-19 と同じ形
  def update
    month = month_param or return
    Balance.save_month!(month, params.permit(balances: %i[account_id amount])[:balances])
    render json: balances_json(month)
  end

  private

  # 入力欄に出すのは、使用中の口座だけ（並び順に）
  def balances_json(month)
    amounts = Balance.where(balance_month: [ month, month.prev_month ])
                     .pluck(:account_id, :balance_month, :amount)
                     .to_h { |account_id, balance_month, amount| [ [ account_id, balance_month ], amount ] }
    rows = Account.active.order(:sort_order, :id).map do |account|
      { account_id: account.id, label: "#{account.bank_name} #{account.label}", member_id: account.member_id,
        amount: amounts[[ account.id, month ]], prev_amount: amounts[[ account.id, month.prev_month ]] }
    end
    { month: month.strftime("%Y-%m"), balances: rows }
  end
end
