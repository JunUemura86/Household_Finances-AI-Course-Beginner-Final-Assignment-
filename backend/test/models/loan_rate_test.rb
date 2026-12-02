require "test_helper"

# T-18〜T-20 ローンの中身の入力チェック（D-8 ②）
class LoanRateTest < ActiveSupport::TestCase
  test "金利は小数点以下3桁まで、誤差なく持てる（D-5 1-1）" do
    rate = LoanRate.create!(loan: loans(:husband_housing), start_month: Date.new(2027, 4, 1), rate: 0.625)

    assert_equal BigDecimal("0.625"), rate.reload.rate
  end

  test "同じローンの同じ月に、金利は1つだけ" do
    rate = LoanRate.new(loan: loans(:husband_housing), start_month: Date.new(2026, 10, 15), rate: 0.5)

    assert_not rate.valid?
    assert_includes rate.errors.full_messages, "適用開始月はすでに登録されています"
  end

  test "金利はマイナスにできない" do
    rate = LoanRate.new(loan: loans(:husband_housing), start_month: Date.new(2027, 4, 1), rate: -0.1)

    assert_not rate.valid?
    assert_includes rate.errors.full_messages, "金利は0以上にしてください"
  end

  test "返済額の上書きも、同じローンの同じ月に1つだけ" do
    override = LoanOverride.new(loan: loans(:husband_housing), start_month: Date.new(2026, 11, 1), monthly_amount: 1)

    assert_not override.valid?
    assert_includes override.errors.full_messages, "適用開始月はすでに登録されています"
  end

  test "繰上返済は、同じ月に「毎月分」と「ボーナス分」の両方を入れられる" do
    prepayment = LoanPrepayment.new(loan: loans(:husband_housing), paid_month: Date.new(2026, 12, 1),
                                    amount: 500_000, prepay_type: "shorten", target: "bonus")

    assert prepayment.valid?
  end

  test "繰上返済の金額は1円以上" do
    prepayment = LoanPrepayment.new(loan: loans(:husband_housing), paid_month: Date.new(2026, 12, 1),
                                    amount: 0, prepay_type: "reduce", target: "monthly")

    assert_not prepayment.valid?
    assert_includes prepayment.errors.full_messages, "金額は0より大きい数にしてください"
  end
end
