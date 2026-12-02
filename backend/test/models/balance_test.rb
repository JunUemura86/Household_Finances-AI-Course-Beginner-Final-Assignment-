require "test_helper"

# T-04 月末残高の入力チェック（D-8 ②）
class BalanceTest < ActiveSupport::TestCase
  def build_balance(**attrs)
    Balance.new({ account: accounts(:wife_living), balance_month: Date.new(2026, 11, 1), amount: 120_000 }.merge(attrs))
  end

  test "テスト用のデータは正しい" do
    assert balances(:husband_salary_october).valid?
  end

  test "年月は、どの日を渡されてもその月の1日に直す（D-5 1-2）" do
    assert_equal Date.new(2026, 11, 1), build_balance(balance_month: Date.new(2026, 11, 30)).balance_month
    assert_equal Date.new(2026, 11, 1), build_balance(balance_month: "2026-11-15").balance_month
  end

  test "同じ口座・同じ月の残高は1つだけ" do
    balance = Balance.new(account: accounts(:husband_salary), balance_month: Date.new(2026, 10, 20), amount: 1)

    assert_not balance.valid?
    assert_includes balance.errors.full_messages, "年月はすでに登録されています"
  end

  test "同じ口座でも、別の月なら入れられる" do
    assert build_balance(account: accounts(:husband_salary)).valid?
  end

  test "残高が空・整数でないなら止める" do
    assert_includes build_balance(amount: nil).tap(&:valid?).errors.full_messages, "残高を入力してください"
    assert_includes build_balance(amount: 100.5).tap(&:valid?).errors.full_messages, "残高は整数で入力してください"
  end

  test "マイナスの残高も入れられる（口座の貸越など）" do
    assert build_balance(amount: -5_000).valid?
  end
end
