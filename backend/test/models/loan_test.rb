require "test_helper"

# T-17 ローンの入力チェック（D-8 ②）
class LoanTest < ActiveSupport::TestCase
  def build_loan(**attrs)
    Loan.new({ member: members(:wife), account: accounts(:wife_living), label: "住宅ローン（妻）", loan_type: "housing",
               lender: "〇〇銀行", original_principal: 20_000_000, final_month: Date.new(2056, 3, 1),
               base_month: Date.new(2026, 10, 1), base_balance: 18_000_000, repayment_method: "equal_payment",
               rate_type: "variable", pay_day: 27 }.merge(attrs))
  end

  test "テスト用のデータは正しい" do
    assert loans(:husband_housing).valid?
  end

  test "何も入れなければ、ボーナス分の残高は0・5年ルールなし・返済中で作られる" do
    loan = build_loan

    assert_equal 0, loan.base_bonus_balance
    assert_not loan.five_year_rule
    assert loan.is_active
  end

  test "年月は、その月の1日に直す" do
    assert_equal Date.new(2026, 10, 1), build_loan(base_month: Date.new(2026, 10, 27)).base_month
  end

  test "5年ルールを使うときは、次に返済額を見直す月が必須" do
    loan = build_loan(five_year_rule: true)

    assert_not loan.valid?
    assert_includes loan.errors.full_messages, "次に返済額を見直す月を入力してください"
  end

  test "5年ルールは、変動金利・元利均等のときだけ使える" do
    loan = build_loan(five_year_rule: true, next_review_month: Date.new(2031, 4, 1), rate_type: "fixed")

    assert_not loan.valid?
    assert_includes loan.errors.full_messages, "5年ルール・125%ルールは変動金利・元利均等のときだけ使えます"
  end

  test "カーローンでは、5年ルールは使えない" do
    loan = build_loan(loan_type: "car", five_year_rule: true, next_review_month: Date.new(2031, 4, 1))

    assert_not loan.valid?
    assert_includes loan.errors.full_messages, "5年ルール・125%ルールはカーローンでは使えません（住宅ローンの決まりです）"
  end

  test "カーローンの返済方法は、元利均等だけ" do
    ok = build_loan(loan_type: "car", rate_type: "fixed")
    ok.valid?
    assert_empty ok.errors[:repayment_method]

    loan = build_loan(loan_type: "car", repayment_method: "equal_principal")

    assert_not loan.valid?
    assert_includes loan.errors.full_messages, "返済方法は、カーローンでは元利均等だけ選べます"
  end

  test "最終返済月は、計算の起点の月以降" do
    loan = build_loan(final_month: Date.new(2026, 9, 1))

    assert_not loan.valid?
    assert_includes loan.errors.full_messages, "最終返済月は計算の起点の月以降にしてください"
  end

  test "ボーナス返済月は1〜12" do
    loan = build_loan(bonus_month_1: 13)

    assert_not loan.valid?
    assert_includes loan.errors.full_messages, "ボーナス返済月（1回目）は12以下にしてください"
  end

  test "ローンの種類は、決まったコードだけ" do
    loan = build_loan(loan_type: "no_such_type")

    assert_not loan.valid?
    assert_includes loan.errors.full_messages, "ローンの種類の選び方が正しくありません"
  end

  test "ローンを消すと、金利・上書き・繰上返済・ひもづく固定費も一緒に消える（D-5 4-4）" do
    assert_difference -> { LoanRate.count } => -1, -> { LoanOverride.count } => -1,
                      -> { LoanPrepayment.count } => -1, -> { Recurring.count } => -1 do
      loans(:husband_housing).destroy!
    end
  end
end
