require "csv"

# 楽天カードの CSV の取り込み（F-01〜F-03、D-6 3）
#
# ① 読み込む（API-05）：parse でファイルを明細にし、preview で重複を除いて費目を自動で振り分ける。保存はしない
# ③ 取り込む（API-06）：import! で、もう一度重複を確かめてから、まとめて保存する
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

  # 取り込む明細に間違いがあるとき（未分類が残っているなど）。message はそのまま画面に出す日本語
  class InvalidRows < StandardError; end

  # 結果。rows は新しい明細（重複を除いたもの）、skipped_count は重複で飛ばした件数
  Preview = Struct.new(:rows, :skipped_count, keyword_init: true)
  Result = Struct.new(:csv_import, :imported_count, :skipped_count, keyword_init: true)

  # 取り込む明細の1件
  Row = Struct.new(:date, :payee, :amount, :memo, keyword_init: true)

  # ファイルの中身（文字の並び）を、取り込む明細の一覧にする
  def self.parse(bytes)
    raise InvalidFile, "ファイルが大きすぎます（1MB まで）" if bytes.bytesize > MAX_BYTES

    new.parse(decode(bytes))
  end

  # ① ファイルを読み、重複を除いて、費目を自動で振り分ける（保存はしない）
  # rows の1件：{ date:, payee:, amount:, memo:, category_id: }（category_id が nil なら未分類）
  def self.preview(card:, bytes:)
    rows, skipped_count = without_duplicates(card, parse(bytes))
    rules = auto_rules
    Preview.new(rows: rows.map { |row| row.to_h.merge(category_id: auto_category_id(rules, row.payee)) },
                skipped_count:)
  end

  # ③ 確認画面で決めた明細を、まとめて保存する（D-6 3-5）
  # rows の1件：{ date:, payee:, amount:, memo:, category_id:, remember: }
  # skipped_count：①で重複として飛ばした件数（画面から送り返してもらう）。③で飛ばした分を足して保存する
  # 全部をひとまとまりで保存し、途中で失敗したら全部やめて、取り込む前の状態に戻す
  def self.import!(card:, file_name:, rows:, skipped_count:)
    rows = rows.map { |row| to_import_row(row) }
    unclassified = rows.count { |row| row[:category_id].nil? }
    raise InvalidRows, "未分類の明細が#{unclassified}件あります。費目を選んでください" if unclassified.positive?

    # 同じお店に、違う費目の「次から自動」があれば止める（どちらのルールにするか決められないため）
    conflict = rows.select { |row| row[:remember] }.group_by { |row| row[:payee] }
                   .find { |_, same| same.map { |row| row[:category_id] }.uniq.size > 1 }
    raise InvalidRows, "「#{conflict.first}」に、次から自動の費目が2つ以上あります。どれか1つにしてください" if conflict

    Transaction.transaction do
      # 同じカードの取り込みを同時に2つ行わないよう、カードの行に鍵をかけてから重複を確かめる
      card.lock!
      new_rows, rechecked = without_duplicates(card, rows.map { |row| row[:source] })
      kept = rows.select { |row| new_rows.any? { |new_row| new_row.equal?(row[:source]) } }

      csv_import = CsvImport.create!(card:, file_name:, imported_at: Time.current,
                                     row_count: kept.size, skipped_count: skipped_count.to_i + rechecked)
      kept.each { |row| create_transaction!(card, csv_import, row) }
      rows.select { |row| row[:remember] }.each { |row| remember_rule!(row) }

      Result.new(csv_import:, imported_count: kept.size, skipped_count: csv_import.skipped_count)
    end
  end

  # 重複を数で比べて除く（D-6 3-3）。同じカード・日付・支出先・金額の明細が、記録済みの数だけ飛ばす
  # 例：ファイルに2件・記録済み1件 → 1件だけ取り込む
  # 戻り値：[新しい明細, 飛ばした件数]
  def self.without_duplicates(card, rows)
    return [ [], 0 ] if rows.empty?

    dates = rows.map(&:date)
    recorded = Transaction.where(card:, date: dates.min..dates.max)
                          .pluck(:date, :payee, :amount).tally
    kept = rows.reject do |row|
      key = [ row.date, row.payee, row.amount ]
      next false unless recorded[key].to_i.positive?

      recorded[key] -= 1
      true
    end
    [ kept, rows.size - kept.size ]
  end

  # 自動振り分けに使うルール（使用中の支出の費目へのもの）。キーワードは支出先と同じようにそろえておく
  def self.auto_rules
    CategoryRule.joins(:category).merge(Category.active.expense).order(:id)
                .map { |rule| [ normalize(rule.keyword), rule.category_id ] }
  end

  # 支出先にキーワードが含まれるルールのうち、キーワードが一番長いものの費目（D-6 3-4）。なければ nil（未分類）
  def self.auto_category_id(rules, payee)
    rules.select { |keyword, _| keyword.present? && payee.include?(keyword) }
         .max_by { |keyword, _| keyword.length }&.last
  end

  # 画面から届いた明細を、保存に使う形にする
  def self.to_import_row(row)
    date = Date.iso8601(row[:date].to_s)
    amount = Integer(row[:amount].to_s, 10)
    category_id = row[:category_id].presence && Integer(row[:category_id].to_s, 10)
    data = { date:, payee: normalize(row[:payee]), amount:, memo: normalize(row[:memo]),
             category_id:, remember: ActiveModel::Type::Boolean.new.cast(row[:remember]) == true }
    data.merge(source: Row.new(**data.slice(*Row.members)))
  rescue ArgumentError, TypeError, Date::Error
    raise InvalidRows, "明細の形が正しくありません。もう一度ファイルを読み込んでください"
  end

  def self.create_transaction!(card, csv_import, row)
    transaction = Transaction.new(date: row[:date], kind: "expense", amount: row[:amount], payee: row[:payee],
                                  card:, memo: row[:memo], source: "csv", csv_import:)
    transaction.assign_items([ { category_id: row[:category_id], amount: nil } ])
    transaction.save!
  end

  # 「このお店は次から自動」：支出先の名前をキーワードにしたルールを作る。同じキーワードがあれば費目を書き換える（D-4 4-5）
  def self.remember_rule!(row)
    rule = CategoryRule.find_or_initialize_by(keyword: row[:payee])
    rule.update!(category_id: row[:category_id])
  end

  private_class_method :without_duplicates, :auto_rules, :auto_category_id, :to_import_row,
                       :create_transaction!, :remember_rule!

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
