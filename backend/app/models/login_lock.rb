# T-21 ログインのロック（1行だけ。5回続けて間違えたら5分ロック：NF-17）
# ロックのしかたは、段階3（ログイン）で作る
class LoginLock < ApplicationRecord
  validates :failed_count, presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
end
