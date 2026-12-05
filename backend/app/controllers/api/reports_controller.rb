# レポート（SC-05、D-4 2-3）
# - API-07 GET /api/reports?month=2026-11&member_id=1  12か月の推移・費目ごとの支出・支出先ランキングをまとめて返す
# 名義を付けなければ夫婦合計
class Api::ReportsController < ApplicationController
  TREND_MONTHS = 12
  RANKING_LIMIT = 10

  def show
    month = month_param or return
    member_id = member_param
    return if member_id == false

    render json: { month: month.strftime("%Y-%m"), trend: trend(month, member_id),
                   by_category: by_category(month, member_id), payees: payees(month, member_id) }
  end

  private

  # 選んだ月までの12か月の、収入・支出（F-10）
  def trend(month, member_id)
    (TREND_MONTHS - 1).downto(0).map do |back|
      target = month.advance(months: -back)
      totals = Transaction.totals(Transaction.in_month(target).of_member(member_id))
      { month: target.strftime("%Y-%m"), income: totals[:income], expense: totals[:expense] }
    end
  end

  # 費目ごとの支出（F-11）。費目に分けた金額で数え（T-11）、金額の大きい順に並べる
  # 0円以下（返金で打ち消された）は出さない。消した費目も、その月に使っていれば出す（過去の月のレポートが変わらないように）
  def by_category(month, member_id)
    totals = Transaction.spent_by_category(Transaction.in_month(month).of_member(member_id)).select { |_, amount| amount.positive? }
    names = Category.where(id: totals.keys).pluck(:id, :name).to_h
    totals.map { |id, amount| { category_id: id, name: names[id], amount: } }.sort_by { |row| -row[:amount] }
  end

  # 支出先ランキング（F-32）。支出の多い順に上位10件と、その件数
  def payees(month, member_id)
    rows = Transaction.in_month(month).of_member(member_id).expense.where.not(payee: [ nil, "" ]).pluck(:payee, :amount)
    rows.group_by(&:first)
        .map { |payee, list| { payee:, amount: list.sum(&:last), count: list.size } }
        .sort_by { |row| -row[:amount] }
        .first(RANKING_LIMIT)
  end
end
