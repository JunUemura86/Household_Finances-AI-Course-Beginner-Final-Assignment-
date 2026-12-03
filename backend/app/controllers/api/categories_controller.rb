# 費目（SC-15、D-4 3-5）
# - API-30 GET    /api/categories        費目の一覧（非表示のものは出さない）
# - API-31 POST   /api/categories        費目を作る
# - API-32 PATCH  /api/categories/:id    費目の名前を変える
# - API-33 DELETE /api/categories/:id    費目を消す（使われていれば非表示：D-4 3-11）
# - API-34 PUT    /api/categories/order  並び順をまとめて保存する（{ "ids": [3, 1, 2] }）
class Api::CategoriesController < ApplicationController
  JSON_FIELDS = %i[id name kind is_active].freeze

  def index
    render json: active_categories.as_json(only: JSON_FIELDS)
  end

  def create
    category = Category.create!(params.permit(:name, :kind))
    render json: category.as_json(only: JSON_FIELDS), status: :created
  end

  # 変えられるのは名前だけ（収入・支出は作ったあとに変えない）
  def update
    category = Category.active.find(params[:id])
    category.update!(params.permit(:name))
    render json: category.as_json(only: JSON_FIELDS)
  end

  def destroy
    Category.active.find(params[:id]).hide_or_destroy!
    head :no_content
  end

  # 返事は、保存したあとの一覧
  def order
    Category.reorder!(params[:ids])
    render json: active_categories.as_json(only: JSON_FIELDS)
  end

  private

  def active_categories
    Category.active.order(:sort_order, :id)
  end
end
