# アプリを起動したときに、毎朝の処理を1回動かす（D-6 1-3）
# PC が消えていた日も、起動してすぐに取り戻せるように。9時より前なら、MorningJob が何もせずに終わる
# 起動したのが Rails のサーバーのときだけ（テストや bin/rails runner では動かさない）
Rails.application.config.after_initialize do
  next unless defined?(Rails::Server) && ENV["SOLID_QUEUE_IN_PUMA"].present?

  MorningJob.perform_later
rescue StandardError => e
  Rails.logger.error("[毎朝の処理] 起動したときの予約に失敗しました：#{e.class} #{e.message}")
end
