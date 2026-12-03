ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Add more helper methods to be used by all tests here...
  end
end

# API のテストで、ログインした状態にするための手順
# テスト用の作り物のパスワードを設定してログインし、終わったら元に戻す
module LoginHelper
  TEST_PASSWORD = "test-password".freeze

  def self.included(base)
    base.setup do
      @original_password_hash = ENV["APP_PASSWORD_HASH"]
      # 計算を軽くするため、ハッシュの強さは最小にする
      ENV["APP_PASSWORD_HASH"] = BCrypt::Password.create(TEST_PASSWORD, cost: BCrypt::Engine::MIN_COST)
    end
    base.teardown { ENV["APP_PASSWORD_HASH"] = @original_password_hash }
  end

  def login
    post "/api/session", params: { password: TEST_PASSWORD }, as: :json
    assert_response :ok
  end

  # 入力の間違い（422）の中から、項目ごとのメッセージを取り出す
  def field_errors
    response.parsed_body["errors"].to_h { |e| [ e["field"], e["message"] ] }
  end
end
