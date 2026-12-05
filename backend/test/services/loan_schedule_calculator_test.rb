require "test_helper"

# ローンの返済予定表の計算（LoanScheduleCalculator）のテスト（D-8 2-1、D-6 4）
# ローンはすべて作り物（D-8 1-5）。データベースには保存せず、メモリの中だけで作って計算する
class LoanScheduleCalculatorTest < ActiveSupport::TestCase
  # 作り物のローンを作る。rates は [["2027-01", 1.0], ...]、overrides は [["2027-01", 80000, nil], ...]
  def build_loan(base: "2026-12", final: "2061-12", balance: 30_000_000, bonus_balance: 0, method: "equal_payment",
                 rate_type: "variable", five_year_rule: false, next_review: nil, bonus_months: [],
                 rates: [ [ "2026-12", 1.0 ] ], overrides: [], prepayments: [])
    loan = Loan.new(member: members(:husband), account: accounts(:husband_salary), label: "作り物のローン",
                    loan_type: "housing", lender: "〇〇銀行", original_principal: balance + bonus_balance,
                    final_month: month(final), base_month: month(base), base_balance: balance,
                    base_bonus_balance: bonus_balance, repayment_method: method, rate_type:, five_year_rule:,
                    next_review_month: next_review && month(next_review), pay_day: 27,
                    bonus_month_1: bonus_months[0], bonus_month_2: bonus_months[1], is_active: true)
    rates.each { |start, rate| loan.loan_rates.build(start_month: month(start), rate:) }
    overrides.each { |start, amount, bonus| loan.loan_overrides.build(start_month: month(start), monthly_amount: amount, bonus_amount: bonus) }
    prepayments.each do |paid, amount, type, target|
      loan.loan_prepayments.build(paid_month: month(paid), amount:, prepay_type: type, target: target || "monthly")
    end
    loan
  end

  def month(text) = Date.strptime(text, "%Y-%m")

  def calc(loan, **options) = LoanScheduleCalculator.new(loan, **options)

  def row(calculator, text) = calculator.row_for(month(text))

  # ---- 元利均等・元金均等（D-6 4-3） ----

  test "元利均等：3,000万円・35年・年1% なら毎月 84,685円（1円未満は切り捨て）" do
    calculator = calc(build_loan)
    first = calculator.schedule.first

    assert_equal 420, calculator.schedule.size
    assert_equal [ month("2027-01"), 84_685, 25_000, 59_685, 29_940_315 ],
                 [ first.month, first.payment, first.interest, first.principal, first.balance ]
    # 2回目：残高 29,940,315 × 1% ÷ 12 = 24,950.26… → 24,950円
    assert_equal [ 84_685, 24_950, 59_735 ], row(calculator, "2027-02").to_h.values_at(:payment, :interest, :principal)
  end

  test "元金均等：毎月の元金は同じで、利息の分だけ返済額が減っていく" do
    calculator = calc(build_loan(balance: 12_000_000, final: "2036-12", method: "equal_principal",
                                 rates: [ [ "2026-12", 2.4 ] ]))

    assert_equal 120, calculator.schedule.size
    # 元金 12,000,000 ÷ 120 = 100,000円、利息 12,000,000 × 2.4% ÷ 12 = 24,000円
    assert_equal [ 124_000, 100_000, 24_000 ], row(calculator, "2027-01").to_h.values_at(:payment, :principal, :interest)
    assert_equal [ 123_800, 100_000, 23_800 ], row(calculator, "2027-02").to_h.values_at(:payment, :principal, :interest)
  end

  test "最終回で残りを全部払い、残高がちょうど 0 になる。元金の合計は借りた残高と同じ" do
    [ "equal_payment", "equal_principal" ].each do |method|
      calculator = calc(build_loan(balance: 10_000_001, final: "2041-12", method:, rates: [ [ "2026-12", 1.234 ] ]))

      assert_equal 0, calculator.schedule.last.balance
      assert_equal month("2041-12"), calculator.payoff_month
      assert_equal 10_000_001, calculator.schedule.sum(&:principal)
    end
  end

  test "金利 0% でも計算できる" do
    calculator = calc(build_loan(balance: 1_200_000, final: "2027-12", rates: [ [ "2026-12", 0 ] ]))

    assert_equal [ 100_000 ] * 12, calculator.schedule.map(&:payment)
    assert_equal 0, calculator.total_interest
  end

  # ---- ボーナス返済（D-6 4-2） ----

  test "ボーナス分は、ボーナス月だけ別の残高で計算される（年2回なら年利 ÷ 2）" do
    calculator = calc(build_loan(balance: 6_000_000, bonus_balance: 1_200_000, final: "2036-12",
                                 bonus_months: [ 6, 12 ], rates: [ [ "2026-12", 1.2 ] ]))
    may = row(calculator, "2027-05")
    june = row(calculator, "2027-06")

    assert_not may.is_bonus_month
    assert_equal 0, may.bonus_payment
    assert june.is_bonus_month
    # ボーナス分の利息：1,200,000 × 1.2% ÷ 2 = 7,200円（毎月分の利息とは別に計算する）
    assert_equal june.monthly_payment + june.bonus_payment, june.payment
    assert june.bonus_payment > 7200
    assert_equal 20, calculator.schedule.count(&:is_bonus_month)
    assert_equal 0, calculator.schedule.last.balance
  end

  test "ボーナス分の利息は、前回のボーナス返済の次の月から今回までの各月の金利を足して計算する" do
    # 1月・7月払い。起点は12月、8〜12月は年1.2%、1月から年1.8%に上がった
    calculator = calc(build_loan(base: "2026-12", balance: 0, bonus_balance: 1_000_000, final: "2036-07",
                                 bonus_months: [ 1, 7 ], rates: [ [ "2026-12", 1.2 ], [ "2027-01", 1.8 ] ]))
    january = row(calculator, "2027-01")
    july = row(calculator, "2027-07")

    # 1月：1,000,000 ×（1.2×5 ＋ 1.8×1）÷ 1200 ＝ 6,500円（1.8% の6か月分 9,000円 ではない）
    assert_equal 6500, january.interest
    # 7月：2〜7月はすべて 1.8% なので、1月の返済後の残高 × 1.8% ÷ 2（1円未満は切り捨て）
    assert_equal (january.balance * 18 / 2000), july.interest
  end

  test "ボーナス返済が年1回なら、1年分の利率で計算する" do
    calculator = calc(build_loan(balance: 0, bonus_balance: 1_000_000, final: "2031-12",
                                 bonus_months: [ 12 ], rates: [ [ "2026-12", 1.2 ] ]))
    first = calculator.schedule.first

    assert_equal month("2027-12"), first.month
    # 利息：1,000,000 × 1.2% = 12,000円（1年分）
    assert_equal 12_000, first.interest
    assert_equal 5, calculator.schedule.size
  end

  # ---- 金利の変更・5年ルール・125%ルール（D-6 4-4・4-5） ----

  test "金利が変わったとき：5年ルールなしなら返済額が変わり、ありなら変わらない" do
    rates = [ [ "2026-12", 1.0 ], [ "2028-01", 2.0 ] ]
    without_rule = calc(build_loan(rates:))
    with_rule = calc(build_loan(rates:, five_year_rule: true, next_review: "2031-12"))

    assert row(without_rule, "2028-01").payment > row(without_rule, "2027-12").payment
    assert_equal row(with_rule, "2027-12").payment, row(with_rule, "2028-01").payment
    # 返済額は同じでも、利息が増えた分だけ元金が減る
    assert row(with_rule, "2028-01").interest > row(with_rule, "2027-12").interest
  end

  test "5年ごとの見直しで返済額が上がっても、前の1.25倍で止まる" do
    calculator = calc(build_loan(rates: [ [ "2026-12", 1.0 ], [ "2027-06", 4.0 ] ], five_year_rule: true,
                                 next_review: "2031-12"))
    before = row(calculator, "2031-11").payment
    after = row(calculator, "2031-12").payment

    assert_equal 84_685, before
    assert_equal (84_685 * 1.25).floor, after
    # 次の見直し（5年後）までは、同じ返済額
    assert_equal after, row(calculator, "2036-11").payment
  end

  test "利息が返済額を超えたら未払利息が持ち越され、最終回にまとめて払われる" do
    # 1月の返済額は年0.5%で決まり、2月から金利が30%に上がる（5年ルールで返済額は変わらない）
    calculator = calc(build_loan(balance: 30_000_000, final: "2031-12",
                                 rates: [ [ "2026-12", 0.5 ], [ "2027-02", 30.0 ] ],
                                 five_year_rule: true, next_review: "2040-01"))
    february = row(calculator, "2027-02")

    # 利息（約 74万円）が返済額を超えるので、返済額を全部利息に回し、元金は 0
    assert_equal row(calculator, "2027-01").payment, february.payment
    assert_equal february.payment, february.interest
    assert_equal 0, february.principal
    assert february.unpaid_interest.positive?
    assert calculator.schedule[-2].unpaid_interest.positive?
    assert_equal [ 0, 0 ], calculator.schedule.last.to_h.values_at(:unpaid_interest, :balance)
  end

  # ---- 返済額の上書き（D-6 4-4） ----

  test "上書きした月から上書きした額になり、そのあと金利が変わると計算し直した額になる" do
    calculator = calc(build_loan(rates: [ [ "2026-12", 1.0 ], [ "2027-06", 1.5 ] ],
                                 overrides: [ [ "2027-03", 85_000, nil ] ]))

    assert_not row(calculator, "2027-02").is_overridden
    assert_equal [ 85_000, true ], row(calculator, "2027-03").to_h.values_at(:payment, :is_overridden)
    assert_equal 85_000, row(calculator, "2027-05").payment
    june = row(calculator, "2027-06")
    assert_not june.is_overridden
    assert_not_equal 85_000, june.payment
  end

  # ---- 繰上返済（D-6 4-6） ----

  test "期間短縮型で完済が早まり、返済額軽減型で返済額が下がる" do
    shorten = calc(build_loan(prepayments: [ [ "2027-06", 3_000_000, "shorten" ] ]))
    reduce = calc(build_loan(prepayments: [ [ "2027-06", 3_000_000, "reduce" ] ]))
    none = calc(build_loan)

    assert shorten.payoff_month < none.payoff_month
    assert_equal 84_685, row(shorten, "2027-07").payment
    assert_equal none.payoff_month, reduce.payoff_month
    assert row(reduce, "2027-07").payment < 84_685
    # 繰上返済した月の残高は、ふつうの返済のあとに 300万円減っている
    assert_equal row(none, "2027-06").balance - 3_000_000, row(shorten, "2027-06").balance
    [ shorten, reduce ].each { |c| assert c.total_interest < none.total_interest }
  end

  test "ボーナス分の繰上返済も効く" do
    loan_options = { balance: 6_000_000, bonus_balance: 1_200_000, final: "2036-12", bonus_months: [ 6, 12 ] }
    none = calc(build_loan(**loan_options))
    prepaid = calc(build_loan(**loan_options, prepayments: [ [ "2027-06", 500_000, "reduce", "bonus" ] ]))

    assert row(prepaid, "2027-12").bonus_payment < row(none, "2027-12").bonus_payment
    assert_equal row(none, "2027-07").monthly_payment, row(prepaid, "2027-07").monthly_payment
  end

  test "期間短縮型の繰上返済のあとに5年ごとの見直しが来ても、早まった完済の月が元に戻らない" do
    prepayments = [ [ "2027-06", 5_000_000, "shorten" ] ]
    with_review = calc(build_loan(five_year_rule: true, next_review: "2031-12", prepayments:))
    without_review = calc(build_loan(prepayments:))

    # 見直しのない場合の完済の月と（1か月の違いまでで）同じ。もとの最終返済月（2061-12）には戻らない
    assert with_review.payoff_month <= without_review.payoff_month.next_month
    assert with_review.payoff_month < month("2058-01")
    assert row(with_review, "2031-12").payment.between?(80_000, 90_000)
  end

  # ---- 試算（D-6 4-7） ----

  test "仮の繰上返済を入れた計算の利息の合計が、繰上返済なしより減る（減る利息は、その差）" do
    loan = build_loan
    extra = LoanScheduleCalculator::Prepayment.new(paid_month: month("2028-04"), amount: 1_000_000,
                                                   prepay_type: "shorten", target: "monthly")
    current = calc(loan)
    simulated = calc(loan, extra_prepayments: [ extra ])

    saved = current.total_interest - simulated.total_interest
    assert saved.positive?
    assert simulated.payoff_month < current.payoff_month
    # 仮の繰上返済は保存しない（ローンの繰上返済は増えない）
    assert_equal 0, loan.loan_prepayments.size
  end

  # ---- そのほか ----

  test "残高：起点の月以前は起点の残高、完済のあとは 0" do
    calculator = calc(build_loan(balance: 1_200_000, final: "2027-12", rates: [ [ "2026-12", 0 ] ]))

    assert_equal 1_200_000, calculator.balance_after(month("2026-12"))
    assert_equal 1_100_000, calculator.balance_after(month("2027-01"))
    assert_equal 0, calculator.balance_after(month("2030-01"))
  end

  test "金利が1つもなければ計算できない" do
    assert_raises(ArgumentError) { calc(build_loan(rates: [])) }
  end
end
