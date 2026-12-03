# T-12 保険の種類
class InsuranceType < ApplicationRecord
  include Hideable
  include Sortable

  has_many :insurances

  # 消すときに「使われているか」を確かめる先（D-4 3-11）
  HIDEABLE_USES = %i[insurances].freeze

  # 前後の空白は取り除いて保存する
  normalizes :name, with: ->(value) { value.strip }

  # 使用中の種類の中で、同じ名前は作れない（非表示にしたものと同じ名前なら作り直せる）
  validates :name, presence: true, length: { maximum: 255 },
                   uniqueness: { conditions: -> { where(is_active: true) }, if: :is_active? }
  validates :is_active, inclusion: { in: [ true, false ] }
  validates :sort_order, presence: true, numericality: { only_integer: true }
end
