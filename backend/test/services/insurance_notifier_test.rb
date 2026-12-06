require "test_helper"

# 保険の更新日・満期日のお知らせメール（InsuranceNotifier）のテスト（D-8 2-3、D-6 1-4・2-2）
# メールは実際には送らず、Rails の標準の仕組み（送ったメールを覚えておく）で確かめる
class InsuranceNotifierTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  # 更新日 2027-01-31 の保険で確かめる（テスト用のデータの「30日前・成功」の履歴とは別の日付）
  RENEWAL = Date.new(2027, 1, 31)

  setup do
    @env = ENV.to_h.slice("MAIL_ENABLED", "NOTIFY_TO")
    ENV["MAIL_ENABLED"] = "true"
    ENV["NOTIFY_TO"] = "husband@example.com, wife@example.com"
    insurances(:car).update!(renewal_date: RENEWAL)
  end

  teardown do
    %w[MAIL_ENABLED NOTIFY_TO].each { |key| ENV[key] = @env[key] }
  end

  def run_on(date) = InsuranceNotifier.run(today: date)

  def logs = NotificationLog.where(insurance: insurances(:car), target_date: RENEWAL).order(:id)

  test "30日前にお知らせを送り、送信履歴に成功を残す。送り先は夫婦2人" do
    assert_emails(1) { assert_equal 1, run_on(RENEWAL - 30) }

    mail = ActionMailer::Base.deliveries.last
    assert_equal %w[husband@example.com wife@example.com], mail.to
    assert_equal "【家計簿】保険の更新日・満期日が近づいています（1件）", mail.subject
    assert_includes mail.body.to_s, "・△△自動車保険：更新日 2027年1月31日（あと30日）"
    assert_equal [ [ 30, "success" ] ], logs.pluck(:days_before, :result)
  end

  test "7日前にもお知らせを送る。成功したものは2回送らない" do
    run_on(RENEWAL - 30)
    assert_emails(0) { run_on(RENEWAL - 29) }
    assert_emails(1) { run_on(RENEWAL - 7) }
    assert_emails(0) { run_on(RENEWAL - 6) }

    assert_equal [ 30, 7 ], logs.pluck(:days_before)
  end

  test "30日前を逃しても、8日前までなら遅れて送る" do
    assert_emails(1) { run_on(RENEWAL - 10) }
    assert_equal [ 30 ], logs.pluck(:days_before)
  end

  test "7日前を過ぎて初めて動いたときは、7日前のお知らせだけ送る（30日前の分は送らない）" do
    assert_emails(1) { run_on(RENEWAL - 3) }
    assert_equal [ 7 ], logs.pluck(:days_before)
    assert_includes ActionMailer::Base.deliveries.last.body.to_s, "（あと3日）"
  end

  test "当日は送り、当日を過ぎたら送らない。31日以上前も送らない" do
    assert_emails(0) { run_on(RENEWAL - 31) }
    assert_emails(1) { run_on(RENEWAL) }
    assert_includes ActionMailer::Base.deliveries.last.body.to_s, "（今日）"

    logs.delete_all
    assert_emails(0) { run_on(RENEWAL + 1) }
  end

  test "送れなかったら失敗を残し、次の時間にもう一度送る" do
    # テストの間だけ、メールの部品を「必ず失敗する」ものに差し替える（終わったら元に戻す）
    InsuranceMailer.define_singleton_method(:upcoming) { |*| raise Net::SMTPAuthenticationError, "認証に失敗" }
    begin
      assert_equal 0, run_on(RENEWAL - 30)
    ensure
      InsuranceMailer.singleton_class.remove_method(:upcoming)
    end
    assert_equal [ "failure" ], logs.pluck(:result)

    assert_emails(1) { run_on(RENEWAL - 30) }
    assert_equal %w[failure success], logs.pluck(:result)
  end

  test "送るものが複数あれば、1通にまとめる" do
    insurances(:medical).update!(maturity_date: RENEWAL - 20)

    assert_emails(1) { assert_equal 2, run_on(RENEWAL - 25) }

    mail = ActionMailer::Base.deliveries.last
    assert_equal "【家計簿】保険の更新日・満期日が近づいています（2件）", mail.subject
    assert_includes mail.body.to_s, "・〇〇医療保険：満期日"
  end

  test "解約した保険には送らない" do
    insurances(:car).update!(is_active: false)

    assert_emails(0) { run_on(RENEWAL - 30) }
  end

  test "MAIL_ENABLED が true でなければ送らず、履歴も残さない" do
    ENV["MAIL_ENABLED"] = "false"

    assert_emails(0) { run_on(RENEWAL - 30) }
    assert_equal 0, logs.count
  end
end
