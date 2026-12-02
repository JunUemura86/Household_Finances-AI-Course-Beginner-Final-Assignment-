require "test_helper"

# T-09 予算の入力チェック（D-8 ②）
class BudgetTest < ActiveSupport::TestCase
  test "テスト用のデータは正しい" do
    assert budgets(:food_monthly).valid?
    assert budgets(:food_december).valid?
  end

  test "「毎月の予算」は、同じ費目に1つだけ（D-5 3-4）" do
    budget = Budget.new(category: categories(:food), amount: 50_000)

    assert_not budget.valid?
    assert_includes budget.errors.full_messages, "対象の月はすでに登録されています"
  end

  test "同じ費目・同じ月の予算は1つだけ。日付はその月の1日に直してから比べる" do
    budget = Budget.new(category: categories(:food), target_month: Date.new(2026, 12, 15), amount: 70_000)

    assert_not budget.valid?
    assert_equal Date.new(2026, 12, 1), budget.target_month
  end

  test "別の月なら入れられる" do
    assert Budget.new(category: categories(:food), target_month: Date.new(2027, 1, 1), amount: 70_000).valid?
  end

  test "予算は支出の費目だけ" do
    budget = Budget.new(category: categories(:salary), amount: 1_000)

    assert_not budget.valid?
    assert_includes budget.errors.full_messages, "費目は支出の費目を選んでください"
  end

  test "予算額はマイナスにできない" do
    budget = Budget.new(category: categories(:daily), amount: -1)

    assert_not budget.valid?
    assert_includes budget.errors.full_messages, "予算額は0以上にしてください"
  end
end
