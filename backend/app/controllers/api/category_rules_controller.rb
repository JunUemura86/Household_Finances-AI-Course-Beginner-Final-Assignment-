# 振り分けルール（SC-15、D-4 3-5、F-03）
# - API-40 GET    /api/category_rules      振り分けルールの一覧
# - API-41 PATCH  /api/category_rules/:id  振り分けルールを直す
# - API-42 DELETE /api/category_rules/:id  振り分けルールを消す
# 作るのは CSV の取り込み（API-06）なので、ここには「作る」はない
class Api::CategoryRulesController < ApplicationController
  JSON_FIELDS = %i[id keyword category_id].freeze

  def index
    rules = CategoryRule.order(:id)
    render json: rules.as_json(only: JSON_FIELDS)
  end

  def update
    rule = CategoryRule.find(params[:id])
    rule.update!(params.permit(:keyword, :category_id))
    render json: rule.as_json(only: JSON_FIELDS)
  end

  # ルールはどこからも使われないので、いつも本当に消す
  def destroy
    CategoryRule.find(params[:id]).destroy!
    head :no_content
  end
end
