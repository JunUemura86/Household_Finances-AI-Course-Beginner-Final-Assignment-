require "test_helper"

# T-16 通知の送信履歴の入力チェック（D-8 ②）
class NotificationLogTest < ActiveSupport::TestCase
  def build_log(**attrs)
    NotificationLog.new({ insurance: insurances(:car), notify_type: "renewal", target_date: Date.new(2027, 4, 1),
                          days_before: 30, sent_at: Time.current, result: "success" }.merge(attrs))
  end

  test "同じお知らせで「成功」したものは2回送らない（D-5 4-5）" do
    log = build_log

    assert_not log.valid?
    assert_includes log.errors.full_messages, "このお知らせはすでに送っています"
  end

  test "「失敗」は何度でも残せる（送り直すため）" do
    assert build_log(result: "failure").valid?
  end

  test "7日前のお知らせは、30日前とは別のものとして送れる" do
    assert build_log(days_before: 7).valid?
  end

  test "何日前かは 30 か 7 だけ" do
    log = build_log(days_before: 10)

    assert_not log.valid?
    assert_includes log.errors.full_messages, "何日前のお知らせかの選び方が正しくありません"
  end
end
