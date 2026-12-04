require "test_helper"

# 資産・月末残高の API（API-18〜20）のテスト
class Api::AssetsControllerTest < ActionDispatch::IntegrationTest
  include LoginHelper

  setup { login }

  def body = response.parsed_body

  # 月末残高を入れる（テスト用のデータ：夫の給与口座 2026年10月 300,000円）
  def balance(account, month, amount)
    Balance.create!(account: accounts(account), balance_month: Date.parse("#{month}-01"), amount:)
  end

  # ---- API-18 ----

  test "いちばん新しく入力した月の合計と、前の月との差、推移を返す" do
    balance(:wife_living, "2026-10", 200_000)
    balance(:husband_salary, "2026-11", 320_000)
    balance(:wife_living, "2026-11", 150_000)

    get "/api/assets"

    assert_response :ok
    assert_equal({ "as_of_month" => "2026-11", "total" => 470_000, "diff_from_prev" => -30_000,
                   "trend" => [ { "month" => "2026-10", "total" => 500_000 },
                                { "month" => "2026-11", "total" => 470_000 } ] }, body)
  end

  test "名義で絞ると、その名義の口座だけで数える" do
    balance(:wife_living, "2026-10", 200_000)

    get "/api/assets", params: { member_id: members(:wife).id }
    assert_equal [ "2026-10", 200_000 ], body.values_at("as_of_month", "total")

    get "/api/assets", params: { member_id: "abc" }
    assert_response :unprocessable_content
  end

  test "前の月に入力がなければ、差は null。入力が1つもなければ合計 0・推移は空" do
    get "/api/assets"
    assert_nil body["diff_from_prev"]

    Balance.delete_all
    get "/api/assets"
    assert_equal({ "as_of_month" => nil, "total" => 0, "diff_from_prev" => nil, "trend" => [] }, body)
  end

  test "推移は、入力した月のうち新しいほうから12か月分。入力していない月は飛ばす" do
    (1..12).each { |m| balance(:wife_living, "2025-#{format('%02d', m)}", m * 1000) }
    balance(:wife_living, "2026-12", 1)

    get "/api/assets"

    months = body["trend"].map { |t| t["month"] }
    assert_equal 12, months.size
    assert_equal [ "2025-03", "2026-12" ], [ months.first, months.last ]
    assert_includes months, "2026-10"
    assert_not_includes months, "2026-11"
  end

  test "消した口座の過去の残高も、合計と推移に含める" do
    accounts(:husband_salary).update!(is_active: false)

    get "/api/assets"
    assert_equal 300_000, body["total"]
  end

  test "マイナスの残高（貸越など）は、合計から引かれる" do
    balance(:wife_living, "2026-10", -50_000)

    get "/api/assets"
    assert_equal 250_000, body["total"]
  end

  # ---- API-19 ----

  test "使用中の口座ごとに、その月と先月の残高を返す" do
    balance(:husband_salary, "2026-11", 320_000)

    get "/api/balances", params: { month: "2026-11" }

    assert_response :ok
    assert_equal "2026-11", body["month"]
    assert_equal [ { "account_id" => accounts(:husband_salary).id, "label" => "〇〇銀行 給与口座",
                     "member_id" => members(:husband).id, "amount" => 320_000, "prev_amount" => 300_000 },
                   { "account_id" => accounts(:wife_living).id, "label" => "△△銀行 生活費口座",
                     "member_id" => members(:wife).id, "amount" => nil, "prev_amount" => nil } ], body["balances"]
  end

  test "消した口座は入力欄に出さない。月の指定が正しくなければ 422" do
    accounts(:wife_living).update!(is_active: false)
    get "/api/balances", params: { month: "2026-11" }
    assert_equal [ accounts(:husband_salary).id ], body["balances"].map { |b| b["account_id"] }

    get "/api/balances"
    assert_response :unprocessable_content
  end

  # ---- API-20 ----

  test "まとめて保存し、空にした残高は消す。マイナスも入れられる" do
    put "/api/balances", params: { month: "2026-10", balances: [
      { account_id: accounts(:husband_salary).id, amount: "" },
      { account_id: accounts(:wife_living).id, amount: "-1000" }
    ] }, as: :json

    assert_response :ok
    assert_equal [ nil, -1000 ], body["balances"].map { |b| b["amount"] }
    assert_not Balance.exists?(account: accounts(:husband_salary))
  end

  test "数字でなければ、どの口座かを添えて 422 で、何も保存しない" do
    put "/api/balances", params: { month: "2026-11", balances: [
      { account_id: accounts(:husband_salary).id, amount: 320_000 },
      { account_id: accounts(:wife_living).id, amount: "百万" }
    ] }, as: :json

    assert_response :unprocessable_content
    assert_equal({ "balances" => "「△△銀行 生活費口座」の残高は、数字で入力してください" }, field_errors)
    assert_not Balance.exists?(balance_month: Date.new(2026, 11, 1))
  end

  test "消した口座の残高は保存できない" do
    accounts(:wife_living).update!(is_active: false)
    put "/api/balances", params: { month: "2026-11", balances: [ { account_id: accounts(:wife_living).id, amount: 1 } ] },
                         as: :json

    assert_response :unprocessable_content
  end
end
