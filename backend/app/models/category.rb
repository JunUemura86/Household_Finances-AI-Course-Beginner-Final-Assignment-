# T-05 費目
class Category < ApplicationRecord
  include Hideable
  include Sortable

  has_many :category_rules
  has_many :transaction_items
  has_many :budgets
  has_many :recurrings

  # 消すときに「使われているか」を確かめる先（D-4 3-11）。振り分けルールは下の hide_or_destroy! で一緒に消すので含めない
  HIDEABLE_USES = %i[transaction_items budgets recurrings].freeze

  # 収入か支出か（D-5 2-1）
  enum :kind, { income: "income", expense: "expense" }, validate: true

  # 前後の空白は取り除いて保存する
  normalizes :name, with: ->(value) { value.strip }

  # 使用中の費目の中で、同じ種類（収入・支出）に同じ名前は作れない。
  # 非表示にした費目と同じ名前なら、作り直せる
  validates :name, presence: true, length: { maximum: 255 },
                   uniqueness: { scope: :kind, conditions: -> { where(is_active: true) }, if: :is_active? }
  validates :is_active, inclusion: { in: [ true, false ] }
  validates :sort_order, presence: true, numericality: { only_integer: true }

  # 費目を消すときは、その費目への振り分けルールも一緒に消す（D-4 3-11）。
  # 残すと、CSV の取り込みで、消した費目に自動で振り分けられてしまうため
  def hide_or_destroy!
    transaction do
      category_rules.destroy_all
      super
    end
  end
end
