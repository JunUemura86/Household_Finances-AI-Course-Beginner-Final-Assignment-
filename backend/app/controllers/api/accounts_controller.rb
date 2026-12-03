# 口座（SC-14、D-4 3-4）
# - API-22 GET    /api/accounts      口座の一覧（非表示のものは出さない）
# - API-23 POST   /api/accounts      口座を作る
# - API-24 PATCH  /api/accounts/:id  口座を直す
# - API-25 DELETE /api/accounts/:id  口座を消す（使われていれば非表示：D-4 3-11）
class Api::AccountsController < ApplicationController
  JSON_FIELDS = %i[id member_id bank_name label is_active].freeze

  def index
    accounts = Account.active.order(:sort_order, :id)
    render json: accounts.as_json(only: JSON_FIELDS)
  end

  def create
    account = Account.create!(account_params)
    render json: account.as_json(only: JSON_FIELDS), status: :created
  end

  def update
    account = Account.active.find(params[:id])
    account.update!(account_params)
    render json: account.as_json(only: JSON_FIELDS)
  end

  def destroy
    Account.active.find(params[:id]).hide_or_destroy!
    head :no_content
  end

  private

  # 画面から受け取ってよい項目。並び順・使用中かは、サーバーが決める
  def account_params
    params.permit(:member_id, :bank_name, :label)
  end
end
