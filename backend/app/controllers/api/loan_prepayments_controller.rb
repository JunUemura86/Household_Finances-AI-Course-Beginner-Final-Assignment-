# 実際の繰上返済（SC-12、D-4 3-6・3-8、T-20）
# - API-62 POST   /api/loans/:loan_id/prepayments  実際の繰上返済を記録する
# - API-63 PATCH  /api/loan_prepayments/:id        実際の繰上返済を直す
# - API-64 DELETE /api/loan_prepayments/:id        実際の繰上返済を消す
# 金額がその時点の残高以上なら、止めずに残高の全部を払ったものとして計算する（一括で完済した記録も残せるように）
# 返事は、計算し直した API-52（ローンの詳細）と同じ形
class Api::LoanPrepaymentsController < ApplicationController
  include LoanJson

  def create
    loan = Loan.find(params[:loan_id])
    loan.loan_prepayments.create!(prepayment_params)
    render json: detail_json(loan.reload), status: :created
  end

  def update
    prepayment = LoanPrepayment.find(params[:id])
    prepayment.update!(prepayment_params)
    render json: detail_json(prepayment.loan.reload)
  end

  def destroy
    prepayment = LoanPrepayment.find(params[:id])
    prepayment.destroy!
    render json: detail_json(prepayment.loan.reload)
  end

  private

  def prepayment_params
    data = params.permit(:paid_month, :amount, :prepay_type, :target, :memo)
    data[:paid_month] = month_to_date(data[:paid_month]) if data.key?(:paid_month)
    data
  end
end
