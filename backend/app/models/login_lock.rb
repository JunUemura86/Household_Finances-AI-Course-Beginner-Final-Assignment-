# T-21 ログインのロック（1行だけ。パスワードは家族で1つなので、ロックも家族全体で1つ）
# 5回続けて間違えたら、5分間ログインできないようにする（NF-17）
class LoginLock < ApplicationRecord
  MAX_FAILURES = 5
  LOCK_DURATION = 5.minutes

  validates :failed_count, presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  # 1行だけの行を返す。ない場合は作る（最初のデータ：D-5 4-6）
  def self.current
    first || create!(failed_count: 0)
  end

  def locked?(now = Time.current)
    locked_until.present? && locked_until > now
  end

  # あと何回間違えるとロックされるか
  def remaining_attempts
    MAX_FAILURES - failed_count
  end

  # 間違えたときに呼ぶ。5回目ならロックし、回数は0に戻す
  def record_failure!(now = Time.current)
    self.failed_count += 1
    if failed_count >= MAX_FAILURES
      self.failed_count = 0
      self.locked_until = now + LOCK_DURATION
    end
    save!
  end

  # ログインできたときに呼ぶ。回数を0に戻す
  def record_success!
    update!(failed_count: 0, locked_until: nil)
  end
end
