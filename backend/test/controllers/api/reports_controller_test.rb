require "test_helper"

# レポート（API-07）とホーム（API-17）のテスト
# テスト用のデータ（2026年10月・すべて夫の口座・カード）：
#   〇〇スーパー 5,000円（食費 4,000円・日用品 1,000円）、電気代 8,000円（水道・光熱費）、給与 250,000円
#   予算：食費 毎月 60,000円（2026年12月だけ 80,000円）。月末残高：夫の給与口座 2026年10月 300,000円
#   保険：△△自動車保険 次の更新日 2027-04-01
class Api::ReportsControllerTest < ActionDispatch::IntegrationTest
  include LoginHelper

  setup { login }

  def body = response.parsed_body

  # ---- API-07 ----

  test "12か月の推移・費目ごとの支出・支出先ランキングを返す" do
    get "/api/reports", params: { month: "2026-10" }

    assert_response :ok
    assert_equal "2026-10", body["month"]
    assert_equal 12, body["trend"].size
    assert_equal [ "2025-11", "2026-10" ], [ body["trend"].first["month"], body["trend"].last["month"] ]
    assert_equal({ "month" => "2026-10", "income" => 250_000, "expense" => 13_000 }, body["trend"].last)
    assert_equal({ "month" => "2025-11", "income" => 0, "expense" => 0 }, body["trend"].first)

    assert_equal [ [ "水道・光熱費", 8000 ], [ "食費", 4000 ], [ "日用品", 1000 ] ],
                 body["by_category"].map { |r| r.values_at("name", "amount") }
    assert_equal [ { "payee" => "電気代", "amount" => 8000, "count" => 1 },
                   { "payee" => "〇〇スーパー", "amount" => 5000, "count" => 1 } ], body["payees"]
  end

  test "名義で絞ると、その名義の収支だけで数える" do
    get "/api/reports", params: { month: "2026-10", member_id: members(:wife).id }

    assert_equal({ "month" => "2026-10", "income" => 0, "expense" => 0 }, body["trend"].last)
    assert_equal [], body["by_category"]
    assert_equal [], body["payees"]
  end

  test "消した費目もその月に使っていれば出し、返金で 0 円以下になった費目は出さない" do
    categories(:daily).update!(is_active: false)
    refund = Transaction.new(date: Date.new(2026, 10, 20), kind: "expense", amount: -1000, payee: "〇〇スーパー",
                             account: accounts(:husband_salary), source: "manual")
    refund.assign_items([ { category_id: categories(:food).id } ])
    refund.save!
    refund2 = Transaction.new(date: Date.new(2026, 10, 21), kind: "expense", amount: -3000, payee: "〇〇スーパー",
                              account: accounts(:husband_salary), source: "manual")
    refund2.assign_items([ { category_id: categories(:food).id } ])
    refund2.save!

    get "/api/reports", params: { month: "2026-10" }

    assert_equal [ [ "水道・光熱費", 8000 ], [ "日用品", 1000 ] ], body["by_category"].map { |r| r.values_at("name", "amount") }
    # 支出先ランキングは、返金も足した合計（5,000 − 1,000 − 3,000 ＝ 1,000円・3件）
    assert_equal({ "payee" => "〇〇スーパー", "amount" => 1000, "count" => 3 }, body["payees"].last)
  end

  test "支出先ランキングは上位10件まで" do
    12.times do |i|
      t = Transaction.new(date: Date.new(2026, 10, 1), kind: "expense", amount: 100 + i, payee: "店#{i}",
                          account: accounts(:husband_salary), source: "manual")
      t.assign_items([ { category_id: categories(:food).id } ])
      t.save!
    end

    get "/api/reports", params: { month: "2026-10" }
    assert_equal 10, body["payees"].size
  end

  test "月・名義の指定が正しくなければ 422" do
    get "/api/reports", params: { month: "2026-13" }
    assert_response :unprocessable_content

    get "/api/reports", params: { month: "2026-10", member_id: "x" }
    assert_response :unprocessable_content
  end

  # ---- API-17 ----

  test "ホームは、今月の収支・資産・予算・近づいている更新日を返す" do
    travel_to Date.new(2026, 10, 25) do
      insurances(:car).update!(renewal_date: Date.new(2026, 11, 10))
      get "/api/dashboard"
    end

    assert_response :ok
    assert_equal "2026-10", body["month"]
    assert_equal({ "income" => 250_000, "expense" => 13_000, "diff" => 237_000 }, body["summary"])
    assert_equal({ "as_of_month" => "2026-10", "total" => 300_000, "diff_from_prev" => nil }, body["assets"])
    assert_equal [ { "category_id" => categories(:food).id, "category_name" => "食費", "budget" => 60_000,
                     "spent" => 4000, "rate" => 7 } ], body["budgets"]
    assert_equal [ { "insurance_id" => insurances(:car).id, "product_name" => "△△自動車保険",
                     "notify_type" => "renewal", "target_date" => "2026-11-10", "days_left" => 16 } ], body["upcoming"]
  end

  test "ホームの予算は使った割合が高い順に3つ。名義を切り替えても変わらない" do
    [ :daily, :utility, :insurance_premium ].each_with_index do |name, i|
      Budget.create!(category: categories(name), amount: [ 1000, 10_000, 100_000 ][i])
    end

    travel_to Date.new(2026, 10, 25) do
      get "/api/dashboard", params: { member_id: members(:wife).id }
    end

    # 日用品 1,000/1,000＝100%、水道・光熱費 8,000/10,000＝80%、食費 4,000/60,000＝7%（保険料 0%は4つ目）
    assert_equal [ [ "日用品", 100 ], [ "水道・光熱費", 80 ], [ "食費", 7 ] ],
                 body["budgets"].map { |b| b.values_at("category_name", "rate") }
    assert_equal({ "income" => 0, "expense" => 0, "diff" => 0 }, body["summary"])
  end

  test "解約した保険・30日より先・過ぎた更新日は出さない" do
    travel_to Date.new(2026, 10, 25) do
      insurances(:car).update!(renewal_date: Date.new(2026, 12, 1))
      insurances(:medical).update!(maturity_date: Date.new(2026, 10, 24))
      get "/api/dashboard"
    end

    assert_equal [], body["upcoming"]
  end
end
