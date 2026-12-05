# 金利の変更（SC-12、D-4 3-6・3-8、T-18）
# - API-56 POST   /api/loans/:loan_id/rates  金利の変更を登録する
# - API-57 PATCH  /api/loan_rates/:id        金利の変更を直す
# - API-58 DELETE /api/loan_rates/:id        金利の変更を消す（最初の1行＝起点の月の金利は消せない）
# 返事は、計算し直した API-52（ローンの詳細）と同じ形
class Api::LoanRatesController < ApplicationController
  include LoanJson

  def create
    loan = Loan.find(params[:loan_id])
    loan.loan_rates.create!(rate_params)
    render json: detail_json(loan.reload), status: :created
  end

  def update
    rate = LoanRate.find(params[:id])
    rate.update!(rate_params)
    render json: detail_json(rate.loan.reload)
  end

  # 金利が1つもないと計算できないので、最初の1行は消せない（D-4 3-8）
  def destroy
    rate = LoanRate.find(params[:id])
    loan = rate.loan
    if loan.loan_rates.first == rate
      return render_field_error(nil, "最初の金利（起点の月の金利）は消せません。打ち間違えたときは直してください")
    end

    rate.destroy!
    render json: detail_json(loan.reload)
  end

  private

  def rate_params
    data = params.permit(:start_month, :rate)
    data[:start_month] = month_to_date(data[:start_month]) if data.key?(:start_month)
    data
  end
end
