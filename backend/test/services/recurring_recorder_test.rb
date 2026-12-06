require "test_helper"

# 固定費の自動記録（RecurringRecorder）のテスト（D-8 2-3、D-6 2-1）
# テスト用のデータ：電気代（毎月27日・8,000円・2026-10-27 まで記録済み）、
#   〇〇医療保険（保険から・毎月26日・3,000円・2026-10-26 まで記録済み）、
#   住宅ローン（夫）（ローンから・毎月27日・金額は空・2026-10-27 まで記録済み）
class RecurringRecorderTest < ActiveSupport::TestCase
  def run_on(date) = RecurringRecorder.run(today: date)

  def recorded(recurring) = Transaction.where(recurring:).order(:date)

  # テスト用の固定費を作る（どの日まで記録したかは、登録した日）
  def build_recurring(registered:, **attrs)
    Recurring.create!({ name: "水道代", amount: 4000, category: categories(:utility), account: accounts(:wife_living),
                        cycle_months: 1, pay_day: 20, start_month: Date.new(2026, 1, 1),
                        recorded_through: registered }.merge(attrs))
  end

  test "毎月の固定費は、支払い日に記録される（記録する中身：D-6 2-1）" do
    run_on(Date.new(2026, 12, 27))

    rows = recorded(recurrings(:electricity))
    assert_equal [ Date.new(2026, 10, 27), Date.new(2026, 11, 27), Date.new(2026, 12, 27) ], rows.map(&:date)
    november = rows.second
    assert_equal [ "expense", 8000, "電気代", accounts(:husband_salary).id, "recurring", "" ],
                 [ november.kind, november.amount, november.payee, november.account_id, november.source, november.memo ]
    assert_equal [ categories(:utility).id ], november.items.map(&:category_id)
    assert_equal Date.new(2026, 12, 27), recurrings(:electricity).reload.recorded_through
  end

  test "毎年・〇か月ごとの固定費は、その周期の月だけ記録され、終了月のあとは記録されない" do
    yearly = build_recurring(registered: Date.new(2026, 1, 1), cycle_months: 12, start_month: Date.new(2025, 4, 1), pay_day: 10)
    every3 = build_recurring(registered: Date.new(2026, 1, 1), cycle_months: 3, start_month: Date.new(2026, 1, 1),
                             end_month: Date.new(2026, 7, 1))

    run_on(Date.new(2026, 12, 31))

    assert_equal [ Date.new(2026, 4, 10) ], recorded(yearly).map(&:date)
    assert_equal [ Date.new(2026, 1, 20), Date.new(2026, 4, 20), Date.new(2026, 7, 20) ], recorded(every3).map(&:date)
  end

  test "31日払いは、2月（うるう年も）・4月などでは月末になる" do
    recurring = build_recurring(registered: Date.new(2027, 12, 31), pay_day: 31, start_month: Date.new(2028, 1, 1))

    run_on(Date.new(2028, 4, 30))

    assert_equal [ Date.new(2028, 1, 31), Date.new(2028, 2, 29), Date.new(2028, 3, 31), Date.new(2028, 4, 30) ],
                 recorded(recurring).map(&:date)
  end

  test "登録した日より前の分は記録されない" do
    recurring = build_recurring(registered: Date.new(2026, 11, 30))

    run_on(Date.new(2026, 12, 31))

    assert_equal [ Date.new(2026, 12, 20) ], recorded(recurring).map(&:date)
  end

  test "2回動かしても二重にならない" do
    run_on(Date.new(2026, 12, 27))

    assert_no_difference("Transaction.count") { run_on(Date.new(2026, 12, 27)) }
  end

  test "消した収支は作り直されない" do
    run_on(Date.new(2026, 11, 30))
    recorded(recurrings(:electricity)).find_by(date: Date.new(2026, 11, 27)).destroy!

    run_on(Date.new(2026, 12, 1))

    assert_not recorded(recurrings(:electricity)).exists?(date: Date.new(2026, 11, 27))
  end

  test "ローンの固定費は、その月の返済予定額になる" do
    run_on(Date.new(2026, 12, 27))

    loan = loans(:husband_housing)
    rows = recorded(recurrings(:husband_housing_loan))
    assert_equal [ Date.new(2026, 11, 27), Date.new(2026, 12, 27) ], rows.map(&:date)
    # 11月は上書きの 80,000円、12月も同じ（返済予定表の返済額と同じ）
    assert_equal [ 80_000, loan.calculator.row_for(Date.new(2026, 12, 1)).payment ], rows.map(&:amount)
  end

  test "ローンのボーナス月は、加算額も含めた返済予定額になる" do
    loan = loans(:husband_housing)
    loan.update!(base_bonus_balance: 1_200_000, bonus_month_1: 12, bonus_month_2: 6)

    run_on(Date.new(2026, 12, 27))

    december = recorded(recurrings(:husband_housing_loan)).find_by(date: Date.new(2026, 12, 27))
    row = loan.reload.calculator.row_for(Date.new(2026, 12, 1))
    assert row.bonus_payment.positive?
    assert_equal row.monthly_payment + row.bonus_payment, december.amount
  end

  test "保険の固定費は、保険料になる" do
    run_on(Date.new(2026, 11, 26))

    assert_equal [ 3000 ], recorded(recurrings(:medical_insurance)).map(&:amount)
  end

  test "使用中でない固定費は記録しない。費目や口座をあとで消しても記録は続く" do
    recurrings(:electricity).update!(is_active: false)
    categories(:insurance_premium).update!(is_active: false)

    run_on(Date.new(2026, 11, 30))

    # 電気代は、テスト用のデータにある10月分だけで、11月分は記録されない
    assert_equal [ Date.new(2026, 10, 27) ], recorded(recurrings(:electricity)).map(&:date)
    assert_equal 1, recorded(recurrings(:medical_insurance)).count
  end
end
