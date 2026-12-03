# 収支（SC-02 収支一覧・SC-03 収支の入力・編集、D-4 2-1・4-2・4-3）
# - API-01 GET    /api/transactions?month=2026-11&member_id=1  その月の収支を全部返す（名義を付けなければ夫婦合計）
# - API-02 POST   /api/transactions      収支を1件作る（費目は複数送れる）
# - API-03 PATCH  /api/transactions/:id  収支を1件直す
# - API-04 DELETE /api/transactions/:id  収支を1件消す
# - API-66 POST   /api/transactions/bulk_destroy  選んだ収支をまとめて消す（{ "ids": [12, 15] }）
# 費目ごとの金額の計算と入力チェックは、モデル（Transaction）で行う
class Api::TransactionsController < ApplicationController
  MONTH_FORMAT = /\A\d{4}-(0[1-9]|1[0-2])\z/

  def index
    month = params[:month].to_s
    return render_param_error("month", "月を正しく指定してください") unless month.match?(MONTH_FORMAT)

    member_id = params[:member_id].presence
    if member_id && Integer(member_id, exception: false).nil?
      return render_param_error("member_id", "名義を正しく指定してください")
    end

    first_day = Date.strptime(month, "%Y-%m")
    transactions = with_details(Transaction.where(date: first_day..first_day.end_of_month))
    transactions = of_member(transactions, member_id.to_i) if member_id
    render json: { month:, transactions: transactions.order(date: :desc, id: :desc).map { |t| transaction_json(t) } }
  end

  # 手で入力する収支なので、記録のしかたは「手入力」に決める
  def create
    transaction = Transaction.new(transaction_params.merge(source: "manual"))
    transaction.assign_items(items_params)
    transaction.save!
    render json: transaction_json(transaction), status: :created
  end

  # 費目（items）を送らなければ、費目はそのまま
  def update
    transaction = with_details(Transaction).find(params[:id])
    transaction.assign_attributes(transaction_params)
    transaction.assign_items(items_params) if params.key?(:items)
    transaction.save!
    render json: transaction_json(transaction.reload)
  end

  def destroy
    Transaction.find(params[:id]).destroy!
    head :no_content
  end

  # 全部消えるか、全部残るかのどちらか。別のタブで先に消していた番号は飛ばす。返事は消した件数
  def bulk_destroy
    ids = Array(params[:ids]).filter_map { |id| Integer(id.to_s, exception: false) }
    return render_param_error("ids", "消す収支を選んでください") if ids.empty?

    deleted = Transaction.transaction { Transaction.where(id: ids).lock.each(&:destroy!) }
    render json: { deleted_count: deleted.size }
  end

  private

  # 画面から受け取ってよい項目。記録のしかた・取り込み履歴・固定費は、サーバーが決める
  def transaction_params
    params.permit(:date, :kind, :amount, :payee, :account_id, :card_id, :memo)
  end

  def items_params
    params.permit(items: %i[category_id amount])[:items]
  end

  # 一覧で、口座・カード・費目を1件ずつ読みにいかないように、まとめて読む
  def with_details(scope)
    scope.includes(:account, :card, transaction_items: :category)
  end

  # 名義で絞る（口座かカードの名義：要件定義書 ③-4）
  def of_member(scope, member_id)
    joined = scope.left_joins(:account, :card)
    joined.where(accounts: { member_id: }).or(joined.where(cards: { member_id: }))
  end

  # API-01 の1件分の形（D-4 4-2）
  def transaction_json(transaction)
    items = transaction.items.zip(transaction.computed_item_amounts).map do |item, computed_amount|
      { category_id: item.category_id, category_name: item.category.name,
        amount: item.amount, computed_amount: }
    end
    # 支出先・メモは、空なら null ではなく空の文字で返す（画面で扱いやすくするため）
    transaction.as_json(only: %i[id date kind amount account_id card_id source])
               .merge(payee: transaction.payee.to_s, payment_label: transaction.payment_label,
                      member_id: transaction.member_id, memo: transaction.memo.to_s, items:)
  end

  def render_param_error(field, message)
    render json: { errors: [ { field:, message: } ] }, status: :unprocessable_content
  end
end
