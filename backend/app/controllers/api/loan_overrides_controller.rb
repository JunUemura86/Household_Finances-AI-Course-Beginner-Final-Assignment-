# 返済額の上書き（SC-12、D-4 3-6・3-8、T-19）
# - API-59 POST   /api/loans/:loan_id/overrides  返済額の上書きを登録する
# - API-60 PATCH  /api/loan_overrides/:id        返済額の上書きを直す
# - API-61 DELETE /api/loan_overrides/:id        返済額の上書きを消す
# 返事は、計算し直した API-52（ローンの詳細）と同じ形
class Api::LoanOverridesController < ApplicationController
  include LoanJson

  def create
    loan = Loan.find(params[:loan_id])
    loan.loan_overrides.create!(override_params)
    render json: detail_json(loan.reload), status: :created
  end

  def update
    override = LoanOverride.find(params[:id])
    override.update!(override_params)
    render json: detail_json(override.loan.reload)
  end

  def destroy
    override = LoanOverride.find(params[:id])
    override.destroy!
    render json: detail_json(override.loan.reload)
  end

  private

  def override_params
    data = params.permit(:start_month, :monthly_amount, :bonus_amount)
    data[:start_month] = month_to_date(data[:start_month]) if data.key?(:start_month)
    data
  end
end
