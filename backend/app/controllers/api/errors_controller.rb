# /api/ で始まる、存在しない住所への返事（D-4 1-5）
# 画面の入り口（index.html）ではなく、404 と日本語のメッセージを JSON で返す
class Api::ErrorsController < ApplicationController
  skip_before_action :require_login
  skip_forgery_protection

  def not_found
    render json: { errors: [ { message: "見つかりません" } ] }, status: :not_found
  end
end
