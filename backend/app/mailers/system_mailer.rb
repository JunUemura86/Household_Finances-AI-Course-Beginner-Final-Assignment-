# アプリの設定を確かめるためのメール（README の「お知らせメールの設定」）
class SystemMailer < ApplicationMailer
  def test_mail(to:)
    mail(to:, subject: "【家計簿】メールの設定の確認")
  end
end
