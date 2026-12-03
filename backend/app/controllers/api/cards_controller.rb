# カード（SC-14、D-4 3-4）
# - API-26 GET    /api/cards      カードの一覧（非表示のものは出さない）
# - API-27 POST   /api/cards      カードを作る
# - API-28 PATCH  /api/cards/:id  カードを直す
# - API-29 DELETE /api/cards/:id  カードを消す（使われていれば非表示：D-4 3-11）
class Api::CardsController < ApplicationController
  JSON_FIELDS = %i[id member_id company label debit_account_id is_active].freeze

  def index
    cards = Card.active.order(:id)
    render json: cards.as_json(only: JSON_FIELDS)
  end

  def create
    card = Card.create!(card_params)
    render json: card.as_json(only: JSON_FIELDS), status: :created
  end

  def update
    card = Card.active.find(params[:id])
    card.update!(card_params)
    render json: card.as_json(only: JSON_FIELDS)
  end

  def destroy
    Card.active.find(params[:id]).hide_or_destroy!
    head :no_content
  end

  private

  # 画面から受け取ってよい項目。使用中かは、サーバーが決める
  def card_params
    params.permit(:member_id, :company, :label, :debit_account_id)
  end
end
