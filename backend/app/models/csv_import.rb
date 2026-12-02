# T-08 CSV の取り込み履歴
class CsvImport < ApplicationRecord
  belongs_to :card
  has_many :transactions

  validates :file_name, presence: true, length: { maximum: 255 }
  validates :imported_at, presence: true
  validates :row_count, :skipped_count, presence: true,
                                        numericality: { only_integer: true, greater_than_or_equal_to: 0 }
end
