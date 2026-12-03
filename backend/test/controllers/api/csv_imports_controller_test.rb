require "test_helper"

# CSV 取り込みの API（API-05・06）のテスト。CSV は作り物
class Api::CsvImportsControllerTest < ActionDispatch::IntegrationTest
  include LoginHelper

  setup { login }

  def body = response.parsed_body

  CSV_TEXT = <<~CSV.freeze
    "利用日","利用者","利用店名・商品名","支払方法","利用金額","手数料/利息","支払総額"
    "2026/10/10","本人","〇〇スーパー","1回払い","5000","0","5000"
    "2026/11/03","本人","△△書店","1回払い","1200","0","1200"
    "2026/11/04","本人","ＥＴＣカード売上","1回払い","210","0","210"
    "","","〇〇ｲﾘｸﾞﾁ","","","",""
  CSV

  # ファイルを送る形（multipart）にする。Shift_JIS にして、楽天カードと同じ形で送る
  def upload(text = CSV_TEXT, name: "enavi202611.csv")
    file = Tempfile.new([ "enavi", ".csv" ])
    file.binmode
    file.write(text.encode(Encoding::Windows_31J))
    file.rewind
    Rack::Test::UploadedFile.new(file.path, "text/csv", true, original_filename: name)
  end

  def preview_csv(**params)
    post "/api/csv_imports/preview", params: { card_id: cards(:husband_rakuten).id, file: upload }.merge(params)
  end

  # ---- API-05 ----

  test "読み込むと、新しい明細と重複の件数を返す（保存はしない）" do
    assert_no_difference("Transaction.count") { preview_csv }

    assert_response :ok
    assert_equal cards(:husband_rakuten).id, body["card_id"]
    assert_equal "enavi202611.csv", body["file_name"]
    assert_equal 2, body["new_count"]
    assert_equal 1, body["skipped_count"]
    assert_equal [ { "date" => "2026-11-03", "payee" => "△△書店", "amount" => 1200, "memo" => "", "category_id" => nil },
                   { "date" => "2026-11-04", "payee" => "ETCカード売上", "amount" => 210, "memo" => "〇〇イリグチ",
                     "category_id" => nil } ], body["rows"]
  end

  test "楽天カードの CSV でなければ 422" do
    preview_csv(file: upload("日付,内容\n2026/11/03,x\n"))

    assert_response :unprocessable_content
    assert_equal({ "file" => "楽天カードの CSV ではないようです" }, field_errors)
  end

  test "ファイルがない・消したカード・ないカードは 422" do
    preview_csv(file: nil)
    assert_equal({ "file" => "ファイルを選んでください" }, field_errors)

    cards(:husband_rakuten).update!(is_active: false)
    preview_csv
    assert_equal [ "card_id" ], field_errors.keys

    preview_csv(card_id: 0)
    assert_response :unprocessable_content
  end

  test "1MB を超えるファイルは 422" do
    preview_csv(file: upload("a" * (1.megabyte + 1)))

    assert_equal({ "file" => "ファイルが大きすぎます（1MB まで）" }, field_errors)
  end

  # ---- API-06 ----

  def import_params(rows)
    { card_id: cards(:husband_rakuten).id, file_name: "enavi202611.csv", skipped_count: 1, rows: }
  end

  def row(**overrides)
    { date: "2026-11-03", payee: "△△書店", amount: 1200, memo: "", category_id: categories(:daily).id,
      remember: true }.merge(overrides)
  end

  test "取り込むと 201 で、件数を返す。「次から自動」のルールもできる" do
    post "/api/csv_imports", params: import_params([ row, row(date: "2026-11-04", payee: "ETCカード売上", amount: 210, remember: false) ]),
                             as: :json

    assert_response :created
    assert_equal 2, body["imported_count"]
    assert_equal 1, body["skipped_count"]
    assert CsvImport.exists?(body["csv_import_id"])
    assert CategoryRule.exists?(keyword: "△△書店")
    assert_not CategoryRule.exists?(keyword: "ETCカード売上")
  end

  test "同じ明細をもう一度取り込むと、全部重複として飛ばす" do
    post "/api/csv_imports", params: import_params([ row ]), as: :json
    post "/api/csv_imports", params: import_params([ row ]), as: :json

    assert_equal 0, body["imported_count"]
    assert_equal 2, body["skipped_count"]
  end

  test "未分類が残っていれば 422 で、何も保存しない" do
    assert_no_difference("CsvImport.count") do
      post "/api/csv_imports", params: import_params([ row(category_id: nil) ]), as: :json
    end

    assert_response :unprocessable_content
    assert_equal({ "rows" => "未分類の明細が1件あります。費目を選んでください" }, field_errors)
  end

  test "支出でない費目を選ぶと 422 で、何も保存しない" do
    assert_no_difference([ "CsvImport.count", "Transaction.count" ]) do
      post "/api/csv_imports", params: import_params([ row(category_id: categories(:salary).id) ]), as: :json
    end

    assert_response :unprocessable_content
    assert_equal({ "items" => "支出の費目を選んでください" }, field_errors)
  end
end
