# お知らせメールを Gmail で送る設定（NF-18、D-7 3-2）
# MAIL_ENABLED=true のときだけ使う。値はすべて .env に書き、リポジトリには入れない
# テストのときは、実際には送らない Rails の標準の仕組み（:test）のままにする
if ENV["MAIL_ENABLED"] == "true" && !Rails.env.test?
  # メールの部品を読み込んだときに設定する（読み込む順番に左右されないように）
  ActiveSupport.on_load(:action_mailer) do
    self.delivery_method = :smtp
    self.raise_delivery_errors = true # 送れなかったことを、送信履歴に「失敗」と残すため
    self.smtp_settings = {
      address: "smtp.gmail.com",
      port: 587,
      user_name: ENV.fetch("GMAIL_ADDRESS", nil),
      password: ENV.fetch("GMAIL_APP_PASSWORD", nil), # Gmail のアプリパスワード
      authentication: :plain,
      enable_starttls_auto: true
    }
  end
end
