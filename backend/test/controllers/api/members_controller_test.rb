require "test_helper"

# 名義の API（API-21）のテスト
class Api::MembersControllerTest < ActionDispatch::IntegrationTest
  include LoginHelper

  test "名義を並び順に返す" do
    login
    get "/api/members"

    assert_response :ok
    assert_equal [ "夫", "妻" ], response.parsed_body.map { |m| m["name"] }
    assert_equal %w[id name], response.parsed_body.first.keys
  end

  test "ログインしていなければ 401" do
    get "/api/members"
    assert_response :unauthorized
  end
end
