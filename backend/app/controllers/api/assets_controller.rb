# 資産（SC-08、D-4 3-3）
# - API-18 GET /api/assets?member_id=1  資産の合計・前の月との差・12か月の推移（名義を付けなければ夫婦合計）
class Api::AssetsController < ApplicationController
  def show
    member_id = member_param
    return if member_id == false

    render json: Balance.summary(member_id:)
  end
end
