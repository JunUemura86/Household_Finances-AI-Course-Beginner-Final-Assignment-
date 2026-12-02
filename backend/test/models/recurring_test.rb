require "test_helper"

# T-10 固定費の入力チェック（D-8 ②）
class RecurringTest < ActiveSupport::TestCase
  def build_recurring(**attrs)
    Recurring.new({ name: "水道代", amount: 4000, category: categories(:utility), account: accounts(:husband_salary),
                    cycle_months: 2, pay_day: 20, start_month: Date.new(2026, 11, 1) }.merge(attrs))
  end

  test "テスト用のデータは正しい" do
    assert recurrings(:electricity).valid?
  end

  test "何も入れなければ、登録した日まで記録済み・使用中で作られる（D-6 2-1）" do
    recurring = build_recurring

    assert_equal Date.current, recurring.recorded_through
    assert recurring.is_active
  end

  test "開始月・終了月は、その月の1日に直す" do
    recurring = build_recurring(start_month: Date.new(2026, 11, 20), end_month: Date.new(2027, 3, 31))

    assert_equal Date.new(2026, 11, 1), recurring.start_month
    assert_equal Date.new(2027, 3, 1), recurring.end_month
  end

  test "支払い日は1〜31" do
    assert build_recurring(pay_day: 31).valid?
    assert_includes build_recurring(pay_day: 0).tap(&:valid?).errors.full_messages, "支払い日は1以上にしてください"
    assert_includes build_recurring(pay_day: 32).tap(&:valid?).errors.full_messages, "支払い日は31以下にしてください"
  end

  test "周期は1以上" do
    assert_includes build_recurring(cycle_months: 0).tap(&:valid?).errors.full_messages, "周期は1以上にしてください"
  end

  test "終了月は開始月以降" do
    assert build_recurring(end_month: Date.new(2026, 11, 1)).valid?
    assert_includes build_recurring(end_month: Date.new(2026, 10, 1)).tap(&:valid?).errors.full_messages,
                    "終了月は開始月以降にしてください"
  end

  test "固定費は支出だけ" do
    recurring = build_recurring(category: categories(:salary))

    assert_not recurring.valid?
    assert_includes recurring.errors.full_messages, "費目は支出の費目を選んでください"
  end
end

# 保険・ローンとのつながり（D-5 3-2）
class RecurringLinkTest < ActiveSupport::TestCase
  test "テスト用のデータは正しい" do
    assert recurrings(:medical_insurance).valid?
    assert recurrings(:husband_housing_loan).valid?
  end

  test "ローンから作られた固定費は、金額が空でよい" do
    assert_nil recurrings(:husband_housing_loan).amount
  end

  test "ローンから作られたもの以外は、金額が必須" do
    recurring = recurrings(:electricity)
    recurring.amount = nil

    assert_not recurring.valid?
    assert_includes recurring.errors.full_messages, "金額を入力してください"
  end

  test "1つのローンに固定費は1つだけ" do
    recurring = recurrings(:husband_housing_loan).dup

    assert_not recurring.valid?
    assert_includes recurring.errors.full_messages, "ローンはすでに登録されています"
  end
end
