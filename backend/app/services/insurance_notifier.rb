# 保険の更新日・満期日のお知らせメール（F-23、NF-18・NF-20、D-6 1-4・2-2）
#
# 加入中の保険の次の更新日・満期日の、30日前と7日前にお知らせする。何度動かしても結果は同じ（D-6 1-2）
# 送信履歴（T-16）に「成功」があれば送らず、「失敗」なら次の時間にもう一度送る。
# PC が消えていて当たる日を逃したときの取り戻し（D-6 1-4）：
# - 30日前〜8日前の間で、30日前のお知らせをまだ送っていない → 30日前のお知らせを送る
# - 7日前〜当日の間で、7日前のお知らせをまだ送っていない → 7日前のお知らせだけ送る（30日前の分は送らない）
# - 当日を過ぎた → 送らない
class InsuranceNotifier
  # 送るべきお知らせを集めて、1通にまとめて送る。送ったお知らせの件数を返す
  def self.run(today: Date.current)
    new(today).run
  end

  def initialize(today)
    @today = today
  end

  def run
    items = due_items
    return 0 if items.empty?

    unless mail_enabled?
      Rails.logger.info("[お知らせメール] MAIL_ENABLED が true でないので送りません：#{summary(items)}")
      return 0
    end
    if recipients.empty?
      Rails.logger.warn("[お知らせメール] NOTIFY_TO が空なので送れません：#{summary(items)}")
      return 0
    end

    deliver(items)
  end

  private

  # まだ送っていない、送るべきお知らせ
  def due_items
    Insurance.where(is_active: true).flat_map do |insurance|
      { "renewal" => insurance.renewal_date, "maturity" => insurance.maturity_date }.filter_map do |type, date|
        next unless date

        days_left = (date - @today).to_i
        days_before = days_before_for(days_left)
        next unless days_before
        next if already_sent?(insurance, type, date, days_before)

        { insurance:, product_name: insurance.product_name, notify_type: type, target_date: date,
          days_left:, days_before: }
      end
    end.sort_by { |item| item[:days_left] }
  end

  # 今日、どちらのお知らせを送る時期か（30日前・7日前）。どちらでもなければ nil
  def days_before_for(days_left)
    if days_left.between?(8, 30) then 30
    elsif days_left.between?(0, 7) then 7
    end
  end

  def already_sent?(insurance, type, date, days_before)
    NotificationLog.success.exists?(insurance:, notify_type: type, target_date: date, days_before:)
  end

  # 1通にまとめて送り、お知らせ1件ごとに送信履歴を残す
  def deliver(items)
    InsuranceMailer.upcoming(items, to: recipients).deliver_now
    log(items, "success")
    items.size
  rescue StandardError => e
    Rails.logger.error("[お知らせメール] 送れませんでした（次の時間にもう一度送ります）：#{e.class} #{e.message}")
    log(items, "failure")
    0
  end

  def log(items, result)
    items.each do |item|
      NotificationLog.create!(insurance: item[:insurance], notify_type: item[:notify_type],
                              target_date: item[:target_date], days_before: item[:days_before],
                              sent_at: Time.current, result:)
    end
  end

  def mail_enabled?
    ENV["MAIL_ENABLED"] == "true"
  end

  # 送り先（夫婦2人。.env の NOTIFY_TO にカンマで区切って書く）
  def recipients
    ENV["NOTIFY_TO"].to_s.split(",").map(&:strip).reject(&:empty?)
  end

  def summary(items)
    items.map { |item| "#{item[:product_name]}（#{item[:target_date]}・あと#{item[:days_left]}日）" }.join("、")
  end
end
