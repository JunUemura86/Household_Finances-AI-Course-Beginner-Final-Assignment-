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
end
