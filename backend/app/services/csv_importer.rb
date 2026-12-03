require "csv"

# 楽天カードの CSV の取り込み（F-01〜F-03、D-6 3）
# この1回目では、ファイルを読んで明細に直すところ（D-6 3-2）を作る
class CsvImporter
  # ファイルの大きさの上限（1か月分は数十KB なので十分：D-6 3-2）
  MAX_BYTES = 1.megabyte

  # 使う列の見出し（何列目かではなく、見出しの名前で探す）
  HEADERS = {
    date: "利用日",
    payee: "利用店名・商品名",
    payment_method: "支払方法",
    amount: "利用金額",
    fee: "手数料/利息"
  }.freeze

  # 補足が2行以上あるときに、メモをつなぐ文字
  MEMO_SEPARATOR = " / ".freeze

  # ファイルが読めないとき。message はそのまま画面に出す日本語
  class InvalidFile < StandardError; end

  # 取り込む明細の1件
  Row = Struct.new(:date, :payee, :amount, :memo, keyword_init: true)

  # ファイルの中身（文字の並び）を、取り込む明細の一覧にする
  def self.parse(bytes)
    raise InvalidFile, "ファイルが大きすぎます（1MB まで）" if bytes.bytesize > MAX_BYTES

    new.parse(decode(bytes))
  end

  # UTF-8 として読めれば UTF-8、読めなければ Shift_JIS（Windows の記号も読める CP932）で読む（NF-11）
  def self.decode(bytes)
    text = bytes.dup.force_encoding(Encoding::UTF_8)
    text = bytes.dup.force_encoding(Encoding::Windows_31J).encode(Encoding::UTF_8) unless text.valid_encoding?
    text.delete_prefix("﻿") # Excel が頭に付ける印（BOM）を取る
  rescue EncodingError
    raise InvalidFile, "楽天カードの CSV ではないようです"
  end

  # 全角・半角をそろえる（D-6 3-2）。例：「ｾﾌﾞﾝ」→「セブン」、「ＥＴＣ」→「ETC」、全角の空白 → 半角の空白
  def self.normalize(text)
    text.to_s.unicode_normalize(:nfkc).gsub(/\s+/, " ").strip
  end

  def parse(text)
    lines = CSV.parse(text)
    columns = find_columns(lines.first)

    rows = []
    current = nil   # 今読んでいる明細（補足・調整の行は、これに足す）
    skipping = false # 分割払いの2回目以降の行と、それに続く補足・調整の行を読み飛ばしている途中か

    lines.drop(1).each do |line|
      cells = columns.transform_values { |index| line[index].to_s.strip }
      next if cells.values.all?(&:empty?)

      if cells[:date].present?
        skipping = later_installment?(cells[:payment_method])
        current = skipping ? nil : new_row(cells)
        rows << current if current
      elsif skipping || current.nil?
        next # 直前の明細がない補足・調整の行は読み飛ばす
      elsif cells[:amount].empty?
        add_memo(current, cells[:payee]) # 補足の行
      else
        adjust(current, cells) # 調整の行（割引など）
      end
    end

    rows.reject { |row| row.amount.zero? }.each { |row| finish(row) }
  end

  private

  # 見出しの行から、使う列が何列目かを探す。見つからなければ楽天カードの CSV ではない
  def find_columns(header)
    names = Array(header).map { |name| self.class.normalize(name).delete_prefix("﻿") }
    HEADERS.transform_values do |name|
      names.index(self.class.normalize(name)) || raise(InvalidFile, "楽天カードの CSV ではないようです")
    end
  end

  # 支払方法が「分割3回払い(2回目)」のように、2回目以降になっているか
  def later_installment?(payment_method)
    count = self.class.normalize(payment_method)[/\((\d+)回目\)/, 1]
    count.present? && count.to_i >= 2
  end

  # 金額は「利用金額 ＋ 手数料/利息」（分割払いの手数料も、使った日の支出に含める）
  def new_row(cells)
    Row.new(date: parse_date(cells[:date]), payee: cells[:payee],
            amount: parse_amount(cells[:amount]) + parse_amount(cells[:fee].presence || "0"),
            memo: [])
  end

  # 調整の行：金額を直前の明細に足し、メモにも「割引 -550円」のように残す
  def adjust(row, cells)
    amount = parse_amount(cells[:amount])
    row.amount += amount
    add_memo(row, "#{cells[:payee]} #{ActiveSupport::NumberHelper.number_to_delimited(amount)}円")
  end

  def add_memo(row, text)
    row.memo << text if text.present?
  end

  # 支出先とメモの全角・半角をそろえ、メモをつなぐ
  def finish(row)
    row.payee = self.class.normalize(row.payee)
    row.memo = row.memo.map { |text| self.class.normalize(text) }.join(MEMO_SEPARATOR)
    row
  end

  def parse_date(text)
    Date.strptime(self.class.normalize(text), "%Y/%m/%d")
  rescue Date::Error
    raise InvalidFile, "日付が読めない行があります（#{text}）"
  end

  def parse_amount(text)
    Integer(self.class.normalize(text).delete(","), 10)
  rescue ArgumentError
    raise InvalidFile, "金額が読めない行があります（#{text}）"
  end
end
