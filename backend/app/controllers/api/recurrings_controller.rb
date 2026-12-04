# 固定費（SC-07、D-4 2-5）
# - API-10 GET    /api/recurrings      固定費の一覧（保険・ローンから作られたものも含む）
# - API-11 POST   /api/recurrings      固定費を作る
# - API-12 PATCH  /api/recurrings/:id  固定費を直す
# - API-13 DELETE /api/recurrings/:id  固定費を消す（それまでに自動で記録された収支は残す）
# 保険・ローンから作られた固定費は、ここでは直せない・消せない（その保険・ローンの画面で直す）
class Api::RecurringsController < ApplicationController
  JSON_FIELDS = %i[id name amount category_id account_id cycle_months pay_day insurance_id loan_id].freeze

  def index
    recurrings = Recurring.includes(:category, :account).order(:id)
    render json: recurrings.map { |r| recurring_json(r) }
  end

  def create
    recurring = Recurring.create!(recurring_params)
    render json: recurring_json(recurring), status: :created
  end

  def update
    recurring = find_editable or return
    recurring.update!(recurring_params)
    render json: recurring_json(recurring)
  end

  def destroy
    recurring = find_editable or return
    recurring.destroy!
    head :no_content
  end

  private

  # 画面から受け取ってよい項目。保険・ローンとのつながり、どの日まで記録したかは、サーバーが決める
  # 年月は "2026-11" の形で受け取り、その月の1日の日付にする（D-4 1-2、D-5 1-2）
  def recurring_params
    data = params.permit(:name, :amount, :category_id, :account_id, :cycle_months, :pay_day, :start_month, :end_month)
    %i[start_month end_month].each do |key|
      data[key] = month_to_date(data[key]) if data.key?(key)
    end
    data
  end

  def month_to_date(value)
    Date.strptime(value.to_s, "%Y-%m") if value.to_s.match?(MONTH_FORMAT)
  end

  def find_editable
    recurring = Recurring.find(params[:id])
    return recurring unless recurring.linked?

    from = recurring.insurance_id ? "保険" : "ローン"
    render_field_error(nil, "#{from}から作られた固定費は、#{from}の画面で直してください")
    nil
  end

  # 一覧の1件。費目名・口座の呼び名も返し、画面が番号から名前を探さなくて済むようにする
  def recurring_json(recurring)
    recurring.as_json(only: JSON_FIELDS).merge(
      category_name: recurring.category.name,
      account_label: "#{recurring.account.bank_name} #{recurring.account.label}",
      start_month: recurring.start_month.strftime("%Y-%m"),
      end_month: recurring.end_month&.strftime("%Y-%m")
    )
  end
end
