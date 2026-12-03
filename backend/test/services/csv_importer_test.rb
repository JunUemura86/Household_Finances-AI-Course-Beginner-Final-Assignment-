require "test_helper"

# 楽天カードの CSV の読み込み（CsvImporter）のテスト（D-8 2-2、D-6 3-2）
# CSV は、楽天カードと同じ見出しを使った作り物。お店の名前・金額は架空のもの
class CsvImporterTest < ActiveSupport::TestCase
  HEADER = %w[利用日 利用者 利用店名・商品名 支払方法 利用金額 手数料/利息 支払総額 12月支払金額 1月繰越残高 新規サイン].freeze

  # 明細の行を、見出しの順に並べた CSV の文字にする
  # 例：line(date: "2026/11/28", payee: "〇〇スーパー", amount: "5000")
  def line(date: "", payee: "", method: "1回払い", amount: "", fee: "")
    [ date, "本人", payee, method, amount, fee, amount, amount, "0", "" ]
  end

  def csv(*lines, header: HEADER)
    CSV.generate(force_quotes: true) do |out|
      out << header
      lines.each { |l| out << l }
    end
  end

  def parse(text) = CsvImporter.parse(text)

  test "ふつうの明細を、日付・支出先・金額にする" do
    rows = parse(csv(line(date: "2026/11/28", payee: "〇〇スーパー", amount: "5000")))

    assert_equal 1, rows.size
    assert_equal Date.new(2026, 11, 28), rows.first.date
    assert_equal "〇〇スーパー", rows.first.payee
    assert_equal 5000, rows.first.amount
    assert_equal "", rows.first.memo
  end

  test "Shift_JIS のファイルも UTF-8 のファイルも、文字化けせずに読める（NF-11）" do
    text = csv(line(date: "2026/11/28", payee: "〇〇スーパー①", amount: "5000"))

    [ text, text.encode(Encoding::Windows_31J), "﻿#{text}" ].each do |file|
      rows = parse(file.b)
      assert_equal "〇〇スーパー1", rows.first.payee # 丸数字も読め、そろえると 1 になる
    end
  end

  test "列の順番を入れ替えたファイルでも、見出しの名前で読める" do
    order = [ 4, 2, 0, 3, 5, 1 ]
    header = order.map { |i| HEADER[i] }
    row = order.map { |i| line(date: "2026/11/28", payee: "〇〇スーパー", amount: "5000")[i] }

    assert_equal 5000, parse(csv(row, header:)).first.amount
  end

  test "楽天カードの形でなければエラーになる" do
    error = assert_raises(CsvImporter::InvalidFile) { parse(csv([ "2026/11/28", "x" ], header: %w[日付 内容])) }
    assert_equal "楽天カードの CSV ではないようです", error.message

    assert_raises(CsvImporter::InvalidFile) { parse("") }
    assert_raises(CsvImporter::InvalidFile) { parse("\xFF\xFE\xFD".b) }
  end

  test "1MB を超えるファイルはエラーになる" do
    error = assert_raises(CsvImporter::InvalidFile) { parse("a" * (1.megabyte + 1)) }
    assert_equal "ファイルが大きすぎます（1MB まで）", error.message
  end

  test "補足の行は直前の明細のメモに入り、2行以上なら「 / 」でつながる" do
    rows = parse(csv(
      line(date: "2026/10/14", payee: "ＥＴＣカード売上", amount: "210"),
      line(payee: "〇〇ｲﾘｸﾞﾁ △△ﾘﾖｳｷ"),
      line(payee: "（通行料）")
    ))

    assert_equal 1, rows.size
    assert_equal "ETCカード売上", rows.first.payee
    assert_equal "〇〇イリグチ △△リヨウキ / (通行料)", rows.first.memo
  end

  test "割引の行は直前の明細に足され、メモにも残る" do
    rows = parse(csv(
      line(date: "2026/11/04", payee: "〇〇書店", amount: "3000"),
      line(payee: "割引", amount: "-300")
    ))

    assert_equal 2700, rows.first.amount
    assert_equal "割引 -300円", rows.first.memo
  end

  test "割引を足して0円になった明細は取り込まない" do
    rows = parse(csv(
      line(date: "2026/11/04", payee: "ＥＴＣカード年会費", amount: "550"),
      line(payee: "割引", amount: "-550"),
      line(date: "2026/11/05", payee: "〇〇スーパー", amount: "1,200")
    ))

    assert_equal [ "〇〇スーパー" ], rows.map(&:payee)
    assert_equal 1200, rows.first.amount
  end

  test "分割払いは「利用金額＋手数料」になり、2回目以降の行（とその補足）は取り込まない" do
    rows = parse(csv(
      line(date: "2026/09/20", payee: "〇〇電器", method: "分割3回払い(2回目)", amount: "798000", fee: "16279"),
      line(payee: "2回目の補足"),
      line(date: "2026/11/20", payee: "△△家具", method: "分割3回払い(1回目)", amount: "798000", fee: "16279"),
      line(date: "2026/09/21", payee: "□□電器", method: "分割６回払い（３回目）", amount: "60000", fee: "900")
    ))

    assert_equal [ "△△家具" ], rows.map(&:payee)
    assert_equal 814_279, rows.first.amount
    assert_equal "", rows.first.memo
  end

  test "返金はマイナスの支出になる" do
    rows = parse(csv(line(date: "2026/11/10", payee: "〇〇スーパー", amount: "-1980")))

    assert_equal(-1980, rows.first.amount)
  end

  test "空の行と、直前の明細がない補足・調整の行は読み飛ばす" do
    rows = parse(csv(
      line(payee: "前の明細がない補足"),
      line(payee: "前の明細がない割引", amount: "-100"),
      Array.new(10, ""),
      line(date: "2026/11/28", payee: "〇〇スーパー", amount: "5000")
    ))

    assert_equal [ 5000 ], rows.map(&:amount)
  end

  test "日付・金額が読めない行があればエラーになる" do
    assert_raises(CsvImporter::InvalidFile) { parse(csv(line(date: "11月28日", payee: "x", amount: "100"))) }
    error = assert_raises(CsvImporter::InvalidFile) { parse(csv(line(date: "2026/11/28", payee: "x", amount: "百円"))) }
    assert_equal "金額が読めない行があります（百円）", error.message
  end

  # ---- 重複・自動振り分け・保存（D-6 3-3〜3-5） ----

  def card = cards(:husband_rakuten)

  # 記録済みのテスト用の明細：2026/10/10 〇〇スーパー 5,000円（夫の楽天カード）
  def supermarket_line = line(date: "2026/10/10", payee: "〇〇スーパー", amount: "5000")

  def preview(*lines) = CsvImporter.preview(card:, bytes: csv(*lines))

  test "重複を数で比べる：ファイル2件・記録済み1件なら1件だけ、記録済み0件なら2件とも" do
    result = preview(supermarket_line, supermarket_line)
    assert_equal 1, result.rows.size
    assert_equal 1, result.skipped_count

    other_day = line(date: "2026/10/11", payee: "〇〇スーパー", amount: "5000")
    result = preview(other_day, other_day)
    assert_equal 2, result.rows.size
    assert_equal 0, result.skipped_count
  end

  test "重複を数で比べる：ファイル2件・記録済み2件なら2件とも飛ばす" do
    transaction = transactions(:supermarket)
    copy = Transaction.new(transaction.attributes.except("id", "created_at", "updated_at"))
    copy.assign_items([ { category_id: categories(:food).id } ])
    copy.save!

    result = preview(supermarket_line, supermarket_line)
    assert_equal 0, result.rows.size
    assert_equal 2, result.skipped_count
  end

  test "ほかのカードの明細は、重複に数えない" do
    other = Card.create!(member: members(:wife), company: "rakuten", label: "妻の楽天カード",
                         debit_account: accounts(:wife_living))

    result = CsvImporter.preview(card: other, bytes: csv(supermarket_line))
    assert_equal 1, result.rows.size
  end

  test "長いキーワードのルールが優先され、当てはまらなければ未分類になる" do
    CategoryRule.create!(keyword: "ｾﾌﾞﾝ", category: categories(:food))
    CategoryRule.create!(keyword: "セブン-イレブン 〇〇店", category: categories(:daily))

    result = preview(
      line(date: "2026/11/01", payee: "セブン-イレブン 〇〇店", amount: "500"),
      line(date: "2026/11/02", payee: "セブン-イレブン △△店", amount: "600"),
      line(date: "2026/11/03", payee: "△△書店", amount: "1200")
    )

    assert_equal [ categories(:daily).id, categories(:food).id, nil ], result.rows.map { |r| r[:category_id] }
  end

  test "消した費目へのルールは使わない" do
    CategoryRule.create!(keyword: "△△書店", category: categories(:daily))
    categories(:daily).update_columns(is_active: false)

    assert_nil preview(line(date: "2026/11/03", payee: "△△書店", amount: "1200")).rows.first[:category_id]
  end

  def import_row(**overrides)
    { date: "2026-11-03", payee: "△△書店", amount: 1200, memo: "", category_id: categories(:daily).id,
      remember: false }.merge(overrides)
  end

  def import!(rows, skipped_count: 0)
    CsvImporter.import!(card:, file_name: "enavi202611.csv", rows:, skipped_count:)
  end

  test "取り込むと、取り込み履歴・収支（CSV・支出）・費目が保存される" do
    result = import!([ import_row(memo: "割引 -100円"), import_row(date: "2026-11-04", amount: -500) ], skipped_count: 3)

    assert_equal 2, result.imported_count
    assert_equal 3, result.skipped_count
    csv_import = result.csv_import
    assert_equal [ "enavi202611.csv", 2, 3 ], [ csv_import.file_name, csv_import.row_count, csv_import.skipped_count ]

    transaction = csv_import.transactions.order(:date).first
    assert transaction.source_csv?
    assert transaction.expense?
    assert_equal card, transaction.card
    assert_equal "割引 -100円", transaction.memo
    assert_equal [ categories(:daily).id ], transaction.items.map(&:category_id)
    assert_equal(-500, csv_import.transactions.order(:date).last.amount)
  end

  test "取り込むときにもう一度重複を確かめ、飛ばした分を件数に足す" do
    result = import!([ import_row(date: "2026-10-10", payee: "〇〇スーパー", amount: 5000), import_row ], skipped_count: 1)

    assert_equal 1, result.imported_count
    assert_equal 2, result.skipped_count
  end

  test "「次から自動」でルールが作られ、同じキーワードがあれば書き換わる" do
    import!([ import_row(remember: true), import_row(date: "2026-11-05", payee: "〇〇スーパー", category_id: categories(:utility).id, remember: true) ])

    assert_equal categories(:daily), CategoryRule.find_by!(keyword: "△△書店").category
    assert_equal categories(:utility), category_rules(:supermarket).reload.category
    assert_equal categories(:utility).id,
                 preview(line(date: "2026/11/09", payee: "〇〇スーパー 駅前店", amount: "800")).rows.first[:category_id]
  end

  test "未分類が残っていれば、何も保存しない" do
    error = assert_raises(CsvImporter::InvalidRows) { import!([ import_row, import_row(category_id: nil) ]) }

    assert_equal "未分類の明細が1件あります。費目を選んでください", error.message
    assert_equal 1, CsvImport.count
  end

  test "途中で失敗したら、何も保存されない" do
    rows = [ import_row(remember: true), import_row(date: "2026-11-05", category_id: categories(:salary).id) ]

    assert_no_difference([ "CsvImport.count", "Transaction.count", "CategoryRule.count" ]) do
      assert_raises(ActiveRecord::RecordInvalid) { import!(rows) }
    end
  end

  test "明細の形が正しくなければエラーになる" do
    assert_raises(CsvImporter::InvalidRows) { import!([ import_row(date: "11月3日") ]) }
    assert_raises(CsvImporter::InvalidRows) { import!([ import_row(amount: "abc") ]) }
  end

  test "同じお店に違う費目の「次から自動」があれば、何も保存しない。同じ費目どうしならよい" do
    rows = [ import_row(remember: true), import_row(date: "2026-11-05", category_id: categories(:food).id, remember: true) ]

    error = assert_raises(CsvImporter::InvalidRows) { import!(rows) }
    assert_equal "「△△書店」に、次から自動の費目が2つ以上あります。どれか1つにしてください", error.message
    assert_equal 1, CsvImport.count

    rows.last[:remember] = false
    assert_equal 2, import!(rows).imported_count
    assert_equal categories(:daily), CategoryRule.find_by!(keyword: "△△書店").category

    same = [ import_row(date: "2026-11-06", remember: true), import_row(date: "2026-11-07", remember: true) ]
    assert_equal 2, import!(same).imported_count
  end
end
