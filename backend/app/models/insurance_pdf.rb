# T-15 保険の書類（PDF）
# ファイル名・大きさ・保存場所は Active Storage が記録する（D-5 2-2）
class InsurancePdf < ApplicationRecord
  # 1ファイル10MB まで（NF-22）
  MAX_FILE_SIZE = 10.megabytes
  # PDF のファイルは、必ずこの文字で始まる（中身で PDF かを確かめるため）
  PDF_HEADER = "%PDF-".b.freeze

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

    errors.add(:file, :not_pdf) unless file.blob.content_type == "application/pdf" && pdf_header?
    errors.add(:file, :too_large, count: MAX_FILE_SIZE / 1.megabyte) if file.blob.byte_size > MAX_FILE_SIZE
  end

  # これから保存するファイルの先頭が、PDF の目印で始まるか。
  # 名前だけ「.pdf」に変えた別のファイル（文字のファイルなど）を断るため
  def pdf_header?
    attachable = attachment_changes["file"]&.attachable
    io = attachable.is_a?(Hash) ? attachable[:io] : attachable
    return true unless io.respond_to?(:read) # すでに保存済みのファイルは、保存したときに確かめている

    head = io.read(PDF_HEADER.bytesize)
    io.rewind
    head.to_s.b == PDF_HEADER
  end
end
