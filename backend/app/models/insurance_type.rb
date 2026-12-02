# T-12 保険の種類
# 消すときの「使われていれば非表示」（D-4 3-11）は、段階4（設定の API）で作る
class InsuranceType < ApplicationRecord
  has_many :insurances

  validates :name, presence: true, length: { maximum: 255 }
  validates :is_active, inclusion: { in: [ true, false ] }
  validates :sort_order, presence: true, numericality: { only_integer: true }
end
