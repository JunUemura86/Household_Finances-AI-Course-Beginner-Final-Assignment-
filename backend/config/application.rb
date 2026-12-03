require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
# require "action_mailbox/engine"
# require "action_text/engine"
require "action_view/railtie"
# require "action_cable/engine"
require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module HouseholdFinances
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    # Only loads a smaller set of middleware suitable for API only apps.
    # Middleware like session, flash, cookies can be added back manually.
    # Skip views, helpers and assets when generating a new resource.
    config.api_only = true

    # 日時はデータベースには世界の標準時（UTC）で入れ、アプリの中では日本時間で扱う（D-5 1-4、NF-10）
    config.time_zone = "Tokyo"

    # エラーメッセージなどは日本語にする（NF-12）。文言は config/locales/ja.yml に書く
    config.i18n.default_locale = :ja

    # ログインの入館証（Cookie）を使う（D-4 1-4）。API モードは標準では Cookie を扱わないので足す
    # - expire_after：最後に使ってから30日間有効（NF-15）。使うたびに期限が延びる
    # - httponly：画面のプログラム（JavaScript）から読めないようにする
    # - same_site: :lax：ほかのサイトから送られた依頼には、入館証を付けない
    # - secure：HTTPS のときだけ送る。AWS のときだけ APP_HTTPS=true にする（D-9 2-4）
    config.session_store :cookie_store,
                         key: "_household_finances_session",
                         expire_after: 30.days,
                         httponly: true,
                         same_site: :lax,
                         secure: ENV["APP_HTTPS"] == "true"
    config.middleware.use ActionDispatch::Cookies
    config.middleware.use config.session_store, config.session_options
  end
end
