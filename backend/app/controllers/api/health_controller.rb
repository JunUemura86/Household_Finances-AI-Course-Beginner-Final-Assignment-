# サーバーが動いているかを答える窓口（段階1の動作確認用）
# データベースにもつながるかを確かめる
class Api::HealthController < ApplicationController
  def show
    ActiveRecord::Base.connection.select_value("SELECT 1")
    render json: { status: "ok" }
  end
end
