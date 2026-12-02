# T-14 保障内容（1つの保険に何行でも）
class InsuranceCoverage < ApplicationRecord
  belongs_to :insurance

  validates :name, presence: true, length: { maximum: 255 }
  validates :amount, numericality: { only_integer: true }, allow_nil: true
  validates :unit, :note, length: { maximum: 255 }
  validates :sort_order, presence: true, numericality: { only_integer: true }
end
