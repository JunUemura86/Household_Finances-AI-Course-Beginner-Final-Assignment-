require "test_helper"

# サーバーの確認用の窓口と、存在しない API の住所の返事（D-4 1-5）
class Api::HealthControllerTest < ActionDispatch::IntegrationTest
  test "動いていれば ok を返す" do
    get "/api/health"

    assert_response :ok
    assert_equal({ "status" => "ok" }, response.parsed_body)
  end

  test "存在しない API の住所は、画面の入り口ではなく 404 の JSON を返す" do
    get "/api/no_such_thing"

    assert_response :not_found
    assert_equal "見つかりません", response.parsed_body["errors"].first["message"]
  end
end
