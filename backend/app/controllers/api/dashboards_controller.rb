# ホーム（SC-01、D-4 3-2・4-6）
# - API-17 GET /api/dashboard?member_id=1  今月の収支・資産・予算（使った割合が高い順に3つ）・近づいている更新日をまとめて返す
# ほかの画面と同じ計算を使い回す（資産：Balance.summary、予算：Budget.month_rows）
class Api::DashboardsController < ApplicationController
  BUDGET_LIMIT = 3
  # 更新日・満期日が、この日数以内に近づいた保険を出す（NF-19）
  UPCOMING_DAYS = 30

  def show
    member_id = member_param
    return if member_id == false

    month = Date.current.beginning_of_month
    render json: { month: month.strftime("%Y-%m"),
                   summary: Transaction.totals(Transaction.in_month(month).of_member(member_id)),
                   assets: Balance.summary(member_id:).slice(:as_of_month, :total, :diff_from_prev),
                   budgets: top_budgets(month), upcoming: }
  end

  private

  # 予算を決めた費目のうち、使った割合（％）が高い順に3つ。予算は家族全体で1つなので、名義では変わらない（F-12）
  def top_budgets(month)
    Budget.month_rows(month).select { |row| row[:budget] }.map do |row|
      rate = row[:budget].positive? ? (row[:spent] * 100.0 / row[:budget]).round : 0
      { category_id: row[:category_id], category_name: row[:name], budget: row[:budget], spent: row[:spent], rate: }
    end.sort_by { |row| -row[:rate] }.first(BUDGET_LIMIT)
  end

  # 加入中の保険の、更新日・満期日まで30日以内のもの（近い順）
  def upcoming
    today = Date.current
    Insurance.where(is_active: true).flat_map do |insurance|
      { renewal: insurance.renewal_date, maturity: insurance.maturity_date }.filter_map do |type, date|
        next unless date

        days_left = (date - today).to_i
        next unless days_left.between?(0, UPCOMING_DAYS)

        { insurance_id: insurance.id, product_name: insurance.product_name, notify_type: type.to_s,
          target_date: date.iso8601, days_left: }
      end
    end.sort_by { |row| row[:days_left] }
  end
end
