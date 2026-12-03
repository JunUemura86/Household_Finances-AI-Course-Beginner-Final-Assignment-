# 消すときのルール（D-4 3-11）。口座・カード・費目・保険の種類で共通
# - どこかで使われていれば、本当には消さずに非表示（is_active を false）にする。過去の収支などが壊れないように
# - 一度も使われていなければ、本当に消す（打ち間違えて作ったものなど）
# 使う側のモデルは、HIDEABLE_USES に「使われている先」（has_many の名前）を並べる
module Hideable
  extend ActiveSupport::Concern

  included do
    # 一覧（GET）には、非表示のものは出さない
    scope :active, -> { where(is_active: true) }
  end

  # どこかで使われているか
  def in_use?
    self.class::HIDEABLE_USES.any? { |name| public_send(name).exists? }
  end

  # 削除を押したときの処理。どちらにするかは自動で決める
  def hide_or_destroy!
    in_use? ? update!(is_active: false) : destroy!
  end
end
