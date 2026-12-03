// CSV 取り込み（SC-04）の API（D-4 4-4・4-5、D-6 3）
import { api } from './client'

/** 読み込んだ明細の1件。category_id が null なら未分類 */
export interface CsvRow {
  date: string
  payee: string
  amount: number
  memo: string
  category_id: number | null
}

/** API-05 の返事 */
export interface CsvPreview {
  card_id: number
  file_name: string
  new_count: number
  skipped_count: number
  rows: CsvRow[]
}

/** API-06 で送る明細。remember は「このお店は次から自動」のチェック */
export interface CsvImportRow extends CsvRow {
  remember: boolean
}

/** API-06 の返事 */
export interface CsvImportResult {
  csv_import_id: number
  imported_count: number
  skipped_count: number
}

/** API-05：カードと CSV ファイルを送り、保存せずに中身を受け取る */
export function previewCsv(cardId: number, file: File): Promise<CsvPreview> {
  const form = new FormData()
  form.append('card_id', String(cardId))
  form.append('file', file)
  return api.post<CsvPreview>('/csv_imports/preview', form)
}

/**
 * API-06：確認画面で決めた明細を、まとめて保存する。
 * skippedCount は①で重複として飛ばした件数（サーバーは③で飛ばした分を足して保存する）
 */
export function importCsv(
  cardId: number,
  fileName: string,
  skippedCount: number,
  rows: CsvImportRow[],
): Promise<CsvImportResult> {
  return api.post<CsvImportResult>('/csv_imports', {
    card_id: cardId,
    file_name: fileName,
    skipped_count: skippedCount,
    rows,
  })
}
