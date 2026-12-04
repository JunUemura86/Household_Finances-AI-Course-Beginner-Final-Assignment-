# 予算（SC-06、D-4 2-4）
# - API-08 GET /api/budgets?month=2026-11  支出の費目ごとの「毎月の予算・この月だけの予算・使った金額」
# - API-09 PUT /api/budgets                 「予算を編集」の内容を、全部の費目まとめて保存する
# 予算は家族全体で1つ（T-09）なので、名義での絞り込みはない
class Api::BudgetsController < ApplicationController
  rescue_from Budget::InvalidInput do |error|
    render_field_error("budgets", error.message)
  end

  def show
    month = month_param or return
    render json: budgets_json(month)
  end

  # 送るデータ：{ "month": "2026-11", "budgets": [{ "category_id": 1, "monthly": 60000, "month_only": null }] }
  # 返事は、保存したあとの API-08 と同じ形
  def update
    month = month_param or return
    items = params.permit(budgets: %i[category_id monthly month_only])[:budgets]
    Budget.save_month!(month, items)
    render json: budgets_json(month)
  end

  private

  # 使用中の支出の費目を並び順に。予算を決めていない費目も返す（編集画面に全部並べるため）
  # budget は、その月に使う予算（「この月だけ」があれば優先：T-09）。予算がなければ null
  def budgets_json(month)
    budgets = Budget.where(target_month: [ nil, month ]).group_by(&:category_id)
    spent = Transaction.spent_by_category(Transaction.where(date: month..month.end_of_month))

    rows = Category.active.expense.order(:sort_order, :id).map do |category|
      monthly = budgets[category.id]&.find { |b| b.target_month.nil? }&.amount
      month_only = budgets[category.id]&.find { |b| b.target_month.present? }&.amount
      { category_id: category.id, name: category.name, monthly:, month_only:,
        budget: month_only || monthly, spent: spent[category.id] }
    end
    { month: month.strftime("%Y-%m"), budgets: rows }
  end
end
