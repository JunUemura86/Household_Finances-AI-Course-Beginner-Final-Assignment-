# T-15 保険の書類（PDF）
# ファイル名・大きさ・保存場所は Active Storage が記録する（D-5 2-2）
class InsurancePdf < ApplicationRecord
  # 1ファイル10MB まで（NF-22）
  MAX_FILE_SIZE = 10.megabytes

  belongs_to :insurance
  # この行を消すと、ファイルも一緒に消える（D-5 4-4）
  has_one_attached :file

  validate :file_must_be_pdf_within_limit

  private

  def file_must_be_pdf_within_limit
    unless file.attached?
      errors.add(:file, :required)
      return
    end

    errors.add(:file, :not_pdf) unless file.blob.content_type == "application/pdf"
    errors.add(:file, :too_large, count: MAX_FILE_SIZE / 1.megabyte) if file.blob.byte_size > MAX_FILE_SIZE
  end
end
