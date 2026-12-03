require "test_helper"

# ログインしていないときの守り（D-4 1-4・3-1、D-8 2-4）
# ログインが必要な API はまだないので、テストの中だけで使う窓口を作って確かめる
class Api::LoginRequiredTest < ActionDispatch::IntegrationTest
  PASSWORD = "test-password".freeze

  # テストの中だけで使う、ログインが必要な窓口
  class ProtectedController < ApplicationController
    def show = render(json: { ok: true })
    def create = render(json: { ok: true }, status: :created)
  end

  setup do
    @original_hash = ENV["APP_PASSWORD_HASH"]
    ENV["APP_PASSWORD_HASH"] = BCrypt::Password.create(PASSWORD, cost: BCrypt::Engine::MIN_COST)
  end

  teardown do
    ENV["APP_PASSWORD_HASH"] = @original_hash
  end

  # テストの間だけ、/api/protected という住所を足す
  def with_protected_route(&block)
    with_routing do |set|
      set.draw do
        namespace :api do
          resource :session, only: %i[show create destroy]
          resource :protected, only: %i[show create], controller: "/api/login_required_test/protected"
        end
      end
      block.call
    end
  end

  # なりすまし防止の確認は、テストの環境では標準で切られているので、この間だけ入れる
  def with_forgery_protection
    original = ActionController::Base.allow_forgery_protection
    ActionController::Base.allow_forgery_protection = true
    ApplicationController.allow_forgery_protection = true
    yield
  ensure
    ActionController::Base.allow_forgery_protection = original
    ApplicationController.allow_forgery_protection = original
  end

  test "ログインしていなければ、ログイン以外の API は 401 を返す" do
    with_protected_route do
      get "/api/protected"

      assert_response :unauthorized
      assert_equal "ログインしてください", response.parsed_body["errors"].first["message"]
    end
  end

  test "ログインしていれば使える" do
    with_protected_route do
      post "/api/session", params: { password: PASSWORD }, as: :json
      get "/api/protected"

      assert_response :ok
    end
  end

  test "作る・直す・消すときは、合言葉（CSRF トークン）がなければ 401 を返す" do
    with_forgery_protection do
      with_protected_route do
        get "/api/session"
        token = response.parsed_body["csrf_token"]
        post "/api/session", params: { password: PASSWORD }, headers: { "X-CSRF-Token" => token }, as: :json
        assert_response :ok
        token = response.parsed_body["csrf_token"]

        post "/api/protected", as: :json
        assert_response :unauthorized

        post "/api/protected", headers: { "X-CSRF-Token" => token }, as: :json
        assert_response :created
      end
    end
  end

  test "動作確認の API と画面の入り口は、ログインしていなくても使える" do
    get "/api/health"
    assert_response :ok

    get "/api/no_such_thing"
    assert_response :not_found
  end
end
