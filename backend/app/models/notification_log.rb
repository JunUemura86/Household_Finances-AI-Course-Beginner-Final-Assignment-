# T-16 通知の送信履歴（保険の更新日・満期日のお知らせメール：D-6 2-2）
class NotificationLog < ApplicationRecord
  belongs_to :insurance

  # お知らせの種類・結果（D-5 2-1）
  enum :notify_type, { renewal: "renewal", maturity: "maturity" }, validate: true
  enum :result, { success: "success", failure: "failure" }, validate: true

  validates :target_date, presence: true
  validates :days_before, inclusion: { in: [ 30, 7 ] }
  validates :sent_at, presence: true
  validate :success_only_once

  private

  # 同じお知らせで「成功」したものは2回送らない。「失敗」は送り直せるように何度でも残せる（D-5 4-5）
  def success_only_once
    return unless success?

    same = NotificationLog.success.where(insurance_id:, notify_type:, target_date:, days_before:)
    same = same.where.not(id:) if persisted?
    errors.add(:base, :already_notified) if same.exists?
  end
end
