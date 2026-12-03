# 並び順（sort_order）を持つもの（口座・費目・保険の種類）で共通の処理
# - 新しく作るときは、並び順を一番うしろにする
# - ↑↓ で並び替えたときは、使用中のもの全部の並びをまとめて保存する（D-4 3-5）
# 使う側のモデルは、Hideable も入れておく（使用中のものだけを並べるため）
module Sortable
  extend ActiveSupport::Concern

  # 送られてきた番号が、使用中のもの全部とそろっていないとき
  # （別のタブで追加・削除した直後など。画面を読み込み直してもらう）
  class OrderMismatch < StandardError; end

  included do
    before_validation :set_last_sort_order, on: :create
  end

  class_methods do
    # ids：使用中のもの全部の番号を、新しい並びの順に並べたもの
    def reorder!(ids)
      ids = Array(ids).map { |id| Integer(id, exception: false) }
      transaction do
        active_ids = active.lock.pluck(:id)
        raise OrderMismatch unless ids.size == active_ids.size && ids.sort == active_ids.sort

        ids.each.with_index(1) do |id, position|
          where(id:).update_all(sort_order: position, updated_at: Time.current)
        end
      end
    end
  end

  private

  def set_last_sort_order
    self.sort_order ||= (self.class.maximum(:sort_order) || 0) + 1
  end
end
