# 毎朝の処理（D-6 1）：固定費の自動記録（F-08）→ お知らせメール（F-23）→ バックアップ（NF-21）
#
# 9時〜23時の毎時0分（config/recurring.yml）と、アプリを起動したとき（config/initializers/morning_job.rb）に動かす。
# PC が9時にスリープしていても、開いた次の1時間以内か、起動したときに取り戻せる（D-6 1-3）。
# どの処理も何度動かしても結果が同じなので、1日に何回動いても問題ない（D-6 1-2）
class MorningJob < ApplicationJob
  # 9時より前は動かさない（朝早くにメールが届かないように：D-6 1-3）
  START_HOUR = 9

  # 同時に2つ動かないようにする（バックアップのフォルダを2つの処理で作り合わないように）
  limits_concurrency to: 1, key: "morning_job", duration: 1.hour

  def perform
    if Time.current.hour < START_HOUR
      Rails.logger.info("[毎朝の処理] #{START_HOUR}時より前なので、動かしません")
      return
    end

    run_step("固定費の記録") { RecurringRecorder.run }
    run_step("お知らせメール") { InsuranceNotifier.run }
    run_step("バックアップ") { BackupRunner.run }
  end

  private

  # 1つが失敗しても、残りは動かす。失敗したものは、次の時間にもう一度動く
  def run_step(name)
    result = yield
    Rails.logger.info("[毎朝の処理] #{name}：#{result.inspect}")
  rescue StandardError => e
    Rails.logger.error("[毎朝の処理] #{name}が失敗しました（次の時間にもう一度動かします）：#{e.class} #{e.message}")
  end
end
