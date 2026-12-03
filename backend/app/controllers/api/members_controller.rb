# 名義（SC-14 などのプルダウン用、D-4 3-4）
# - API-21 GET /api/members  名義（夫・妻）の一覧
# 名義は最初から用意しておくもので、画面からは直さない
class Api::MembersController < ApplicationController
  def index
    members = Member.order(:sort_order, :id)
    render json: members.as_json(only: %i[id name])
  end
end
