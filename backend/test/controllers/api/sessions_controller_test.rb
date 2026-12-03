require "test_helper"

# ログインの API（API-14〜16）のテスト（D-8 ③、2-4）
class Api::SessionsControllerTest < ActionDispatch::IntegrationTest
  PASSWORD = "test-password".freeze

  setup do
    # テスト用の作り物のパスワード。計算を軽くするため、ハッシュの強さは最小にする
    @original_hash = ENV["APP_PASSWORD_HASH"]
    ENV["APP_PASSWORD_HASH"] = BCrypt::Password.create(PASSWORD, cost: BCrypt::Engine::MIN_COST)
  end

  teardown do
    ENV["APP_PASSWORD_HASH"] = @original_hash
  end

  def login(password = PASSWORD)
    post "/api/session", params: { password: }, as: :json
  end

  def error_message
    response.parsed_body["errors"].first["message"]
  end

  test "ログインしていなければ logged_in は false。合言葉（CSRF トークン）も受け取れる" do
    get "/api/session"

    assert_response :ok
    assert_equal false, response.parsed_body["logged_in"]
    assert response.parsed_body["csrf_token"].present?
  end

  test "正しいパスワードでログインでき、そのあとは logged_in が true になる" do
    login
    assert_response :ok

    get "/api/session"
    assert_equal true, response.parsed_body["logged_in"]
  end

  test "入館証（Cookie）は30日間有効で、画面のプログラムからは読めない（NF-15）" do
    freeze_time do
      login
      cookie = response.headers["Set-Cookie"].to_s

      assert_includes cookie, "_household_finances_session="
      assert_includes cookie, "expires=#{30.days.from_now.utc.httpdate}"
      assert_match(/httponly/i, cookie)
      assert_match(/samesite=lax/i, cookie)
    end
  end

  test "パスワードが違えば 422 で、あと何回まちがえられるかを返す" do
    login("wrong")

    assert_response :unprocessable_content
    assert_equal "password", response.parsed_body["errors"].first["field"]
    assert_equal "パスワードが違います（あと4回まちがえると、5分間ログインできなくなります）", error_message
  end

  test "パスワードが空なら 422 で、間違えた回数には数えない" do
    login("")

    assert_response :unprocessable_content
    assert_equal "パスワードを入力してください", error_message
    assert_equal 0, LoginLock.current.failed_count
  end

  test "5回続けて間違えたら 429 でロックし、5分間は正しいパスワードでも入れない（NF-17）" do
    freeze_time do
      4.times { login("wrong") }
      assert_response :unprocessable_content

      login("wrong")
      assert_response :too_many_requests
      assert_match "5分間ログインできません", error_message

      travel 4.minutes + 59.seconds
      login
      assert_response :too_many_requests

      travel 1.second
      login
      assert_response :ok
    end
  end

  test "ログインできたら、間違えた回数は0に戻る" do
    3.times { login("wrong") }
    login

    assert_equal 0, LoginLock.current.failed_count
  end

  test "ログアウトすると、ログインしていない状態に戻る" do
    login
    delete "/api/session"
    assert_response :no_content

    get "/api/session"
    assert_equal false, response.parsed_body["logged_in"]
  end

  test "パスワードのハッシュが .env にないときは、設定してほしいと伝える" do
    ENV["APP_PASSWORD_HASH"] = ""
    login

    assert_response :service_unavailable
    assert_match "APP_PASSWORD_HASH", error_message
  end
end
