# CSV 取り込み（SC-04、D-4 2-2・4-4・4-5、D-6 3）
# - API-05 POST /api/csv_imports/preview  カードと CSV ファイル（multipart）を受け取り、保存せずに中身を返す
# - API-06 POST /api/csv_imports          確認画面で決めた明細を、まとめて保存する
# ファイルの読み方・重複・自動振り分け・保存は CsvImporter で行う
class Api::CsvImportsController < ApplicationController
  rescue_from CsvImporter::InvalidFile do |error|
    render_field_error("file", error.message)
  end

  rescue_from CsvImporter::InvalidRows do |error|
    render_field_error("rows", error.message)
  end

  # API-05
  def preview
    card = find_card or return
    file = params[:file]
    return render_field_error("file", "ファイルを選んでください") unless file.respond_to?(:read)
    # 大きなファイルは、読み込む前に止める
    if file.size > CsvImporter::MAX_BYTES
      return render_field_error("file", "ファイルが大きすぎます（1MB まで）")
    end

    result = CsvImporter.preview(card:, bytes: file.read)
    render json: { card_id: card.id, file_name: file.original_filename.to_s,
                   new_count: result.rows.size, skipped_count: result.skipped_count,
                   rows: result.rows.map { |row| row.merge(date: row[:date].iso8601) } }
  end

  # API-06
  def create
    card = find_card or return
    data = params.permit(:file_name, :skipped_count, rows: %i[date payee amount memo category_id remember])
    result = CsvImporter.import!(card:, file_name: data[:file_name].to_s, rows: Array(data[:rows]),
                                 skipped_count: data[:skipped_count])
    render json: { csv_import_id: result.csv_import.id, imported_count: result.imported_count,
                   skipped_count: result.skipped_count }, status: :created
  end

  private

  # 取り込めるのは、使用中の楽天カードだけ（今は楽天カードの CSV だけ読める）
  def find_card
    card = Card.active.rakuten.find_by(id: params[:card_id])
    return card if card

    render_field_error("card_id", "カードを選んでください（使用中の楽天カードだけ取り込めます）")
    nil
  end

  def render_field_error(field, message)
    render json: { errors: [ { field:, message: } ] }, status: :unprocessable_content
  end
end
