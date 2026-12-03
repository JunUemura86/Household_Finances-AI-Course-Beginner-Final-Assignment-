# 保険の種類（SC-15、D-4 3-5）
# - API-35 GET    /api/insurance_types        保険の種類の一覧（非表示のものは出さない）
# - API-36 POST   /api/insurance_types        保険の種類を作る
# - API-37 PATCH  /api/insurance_types/:id    保険の種類の名前を変える
# - API-38 DELETE /api/insurance_types/:id    保険の種類を消す（使われていれば非表示：D-4 3-11）
# - API-39 PUT    /api/insurance_types/order  並び順をまとめて保存する（{ "ids": [3, 1, 2] }）
class Api::InsuranceTypesController < ApplicationController
  JSON_FIELDS = %i[id name is_active].freeze

  def index
    render json: active_types.as_json(only: JSON_FIELDS)
  end

  def create
    insurance_type = InsuranceType.create!(params.permit(:name))
    render json: insurance_type.as_json(only: JSON_FIELDS), status: :created
  end

  def update
    insurance_type = InsuranceType.active.find(params[:id])
    insurance_type.update!(params.permit(:name))
    render json: insurance_type.as_json(only: JSON_FIELDS)
  end

  def destroy
    InsuranceType.active.find(params[:id]).hide_or_destroy!
    head :no_content
  end

  # 返事は、保存したあとの一覧
  def order
    InsuranceType.reorder!(params[:ids])
    render json: active_types.as_json(only: JSON_FIELDS)
  end

  private

  def active_types
    InsuranceType.active.order(:sort_order, :id)
  end
end
