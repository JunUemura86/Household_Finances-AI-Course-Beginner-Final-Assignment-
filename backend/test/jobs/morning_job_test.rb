require "test_helper"
require "fugit" # 予定表（config/recurring.yml）の時刻の書き方を読む部品（Solid Queue と一緒に入っている）

# 毎朝の処理（MorningJob）のテスト（D-6 1）
class MorningJobTest < ActiveJob::TestCase
  # テストの間だけ、3つの処理を「呼ばれたことを記録する」ものに差し替える（終わったら元に戻す）
  def with_steps(failing: nil)
    called = []
    originals = { RecurringRecorder => RecurringRecorder.method(:run), InsuranceNotifier => InsuranceNotifier.method(:run),
                  BackupRunner => BackupRunner.method(:run) }
    originals.each_key do |klass|
      klass.define_singleton_method(:run) do |**|
        called << klass
        raise "失敗" if klass == failing

        :ok
      end
    end
    yield called
  ensure
    originals.each { |klass, method| klass.define_singleton_method(:run, method) }
  end

  test "9時以降は、固定費の記録 → お知らせメール → バックアップの順に動かす" do
    with_steps do |called|
      travel_to Time.zone.parse("2026-12-06 09:00") do
        MorningJob.perform_now
      end
      assert_equal [ RecurringRecorder, InsuranceNotifier, BackupRunner ], called
    end
  end

  test "9時より前は動かさない（日本時間で）" do
    with_steps do |called|
      travel_to Time.zone.parse("2026-12-06 08:59") do
        MorningJob.perform_now
      end
      assert_empty called
    end
  end

  test "1つが失敗しても、残りは動かす" do
    with_steps(failing: InsuranceNotifier) do |called|
      travel_to Time.zone.parse("2026-12-06 10:00") do
        assert_nothing_raised { MorningJob.perform_now }
      end
      assert_equal [ RecurringRecorder, InsuranceNotifier, BackupRunner ], called
    end
  end

  test "予定表では、日本時間の9時〜23時の毎時0分に動く" do
    schedule = YAML.load_file(Rails.root.join("config/recurring.yml"), aliases: true).dig("production", "morning_job", "schedule")
    cron = Fugit.parse_cron(schedule)

    assert_equal Time.zone.parse("2026-12-07 09:00"), cron.next_time(Time.zone.parse("2026-12-06 23:30")).to_t
    assert_equal Time.zone.parse("2026-12-06 15:00"), cron.next_time(Time.zone.parse("2026-12-06 14:05")).to_t
  end
end
