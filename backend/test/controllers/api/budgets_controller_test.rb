require "test_helper"

# 予算の API（API-08・09）のテスト
class Api::BudgetsControllerTest < ActionDispatch::IntegrationTest
  include LoginHelper

  setup { login }

  def body = response.parsed_body

  def row(name) = body["budgets"].find { |b| b["name"] == name }

  # テスト用のデータ：食費の予算は毎月 60,000円、2026年12月だけ 80,000円
  # 2026年10月の支出：〇〇スーパー 5,000円（食費 4,000円・日用品 1,000円）、電気代 8,000円（水道・光熱費）

  test "支出の費目を並び順に、予算を決めていない費目も含めて返す。収入の費目は返さない" do
    get "/api/budgets", params: { month: "2026-10" }

    assert_response :ok
    assert_equal "2026-10", body["month"]
    assert_equal %w[食費 日用品 水道・光熱費 住宅ローン返済 保険料], body["budgets"].map { |b| b["name"] }
    assert_equal({ "category_id" => categories(:food).id, "name" => "食費", "monthly" => 60_000,
                   "month_only" => nil, "budget" => 60_000, "spent" => 4000 }, row("食費"))
    assert_nil row("日用品")["budget"]
  end

  test "使った金額は、費目に分けた金額の夫婦合計" do
    get "/api/budgets", params: { month: "2026-10" }

    assert_equal [ 4000, 1000, 8000, 0 ], %w[食費 日用品 水道・光熱費 保険料].map { |n| row(n)["spent"] }
  end

  test "この月だけの予算があれば、毎月の予算より優先する" do
    get "/api/budgets", params: { month: "2026-12" }

    assert_equal [ 60_000, 80_000, 80_000 ], row("食費").values_at("monthly", "month_only", "budget")
  end

  test "月の指定が正しくなければ 422" do
    get "/api/budgets", params: { month: "2026-13" }

    assert_response :unprocessable_content
    assert_equal({ "month" => "月を正しく指定してください" }, field_errors)
  end

  test "まとめて保存し、空にした予算は消す。送らなかった費目はそのまま" do
    put "/api/budgets", params: { month: "2026-12", budgets: [
      { category_id: categories(:food).id, monthly: 65_000, month_only: nil },
      { category_id: categories(:daily).id, monthly: "", month_only: "8000" }
    ] }, as: :json

    assert_response :ok
    assert_equal [ 65_000, nil, 65_000 ], row("食費").values_at("monthly", "month_only", "budget")
    assert_equal [ nil, 8000, 8000 ], row("日用品").values_at("monthly", "month_only", "budget")
    assert_not Budget.exists?(category: categories(:food), target_month: Date.new(2026, 12, 1))
  end

  test "ほかの月の「この月だけ」の予算は消さない" do
    put "/api/budgets", params: { month: "2026-11", budgets: [
      { category_id: categories(:food).id, monthly: 60_000, month_only: nil }
    ] }, as: :json

    assert Budget.exists?(category: categories(:food), target_month: Date.new(2026, 12, 1))
  end

  test "金額が正しくなければ、どの費目かを添えて 422 で、何も保存しない" do
    [ "-1", "abc" ].each do |amount|
      put "/api/budgets", params: { month: "2026-12", budgets: [
        { category_id: categories(:daily).id, monthly: 5000, month_only: nil },
        { category_id: categories(:food).id, monthly: amount, month_only: nil }
      ] }, as: :json

      assert_response :unprocessable_content
      assert_equal({ "budgets" => "「食費」の予算額は、0以上の数字で入力してください" }, field_errors)
    end
    assert_not Budget.exists?(category: categories(:daily))
  end

  test "収入の費目・消した費目には予算を決められない" do
    categories(:daily).update!(is_active: false)

    [ categories(:salary), categories(:daily) ].each do |category|
      put "/api/budgets", params: { month: "2026-12", budgets: [ { category_id: category.id, monthly: 1000 } ] }, as: :json
      assert_response :unprocessable_content
    end
  end
end
