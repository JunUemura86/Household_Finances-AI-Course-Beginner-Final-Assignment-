require "test_helper"

# 金利・上書き・繰上返済（API-56〜64）と、繰上返済の試算（API-65）のテスト
# テスト用のデータ：住宅ローン（夫）。起点 2026-10・残高 2,700万円・年0.475%・最終 2056-03・5年ルールあり（見直し 2031-04）
#   上書き 2026-11 から 80,000円、繰上返済 2026-12 に 100万円（期間短縮型）
class Api::LoanItemsControllerTest < ActionDispatch::IntegrationTest
  include LoginHelper

  setup { login }

  def body = response.parsed_body

  def loan = loans(:husband_housing)

  def payment_in(month) = body["schedule"].find { |row| row["month"] == month }&.fetch("payment")

  # ---- 金利（API-56〜58） ----

  test "金利の変更を登録すると、計算し直した詳細を返す" do
    post "/api/loans/#{loan.id}/rates", params: { start_month: "2027-04", rate: 0.725 }, as: :json

    assert_response :created
    assert_equal [ [ "2026-10", 0.475 ], [ "2027-04", 0.725 ] ], body["rates"].map { |r| r.values_at("start_month", "rate") }
    assert_equal 0.725, body["schedule"].find { |row| row["month"] == "2027-04" }["rate"]
  end

  test "金利を直す・消す。最初の1行（起点の月の金利）は消せない" do
    post "/api/loans/#{loan.id}/rates", params: { start_month: "2027-04", rate: 0.725 }, as: :json
    added = body["rates"].last["id"]

    patch "/api/loan_rates/#{added}", params: { rate: 0.6 }, as: :json
    assert_equal 0.6, body["rates"].last["rate"]

    delete "/api/loan_rates/#{added}"
    assert_response :ok
    assert_equal 1, body["rates"].size

    delete "/api/loan_rates/#{loan_rates(:husband_housing_start).id}"
    assert_response :unprocessable_content
    assert_match "最初の金利", field_errors[nil]
  end

  test "同じ月の金利は2つ登録できない。金利は 0 以上" do
    post "/api/loans/#{loan.id}/rates", params: { start_month: "2026-10", rate: 1 }, as: :json
    assert_equal({ "start_month" => "適用開始月はすでに登録されています" }, field_errors)

    post "/api/loans/#{loan.id}/rates", params: { start_month: "2027-04", rate: -1 }, as: :json
    assert_equal({ "rate" => "金利は0以上にしてください" }, field_errors)
  end

  # ---- 上書き（API-59〜61） ----

  test "上書きを登録・直す・消すと、返済予定表が計算し直される" do
    post "/api/loans/#{loan.id}/overrides", params: { start_month: "2027-01", monthly_amount: 90_000 }, as: :json
    assert_response :created
    assert_equal 90_000, payment_in("2027-01")
    added = body["overrides"].last["id"]

    patch "/api/loan_overrides/#{added}", params: { monthly_amount: 95_000 }, as: :json
    assert_equal 95_000, payment_in("2027-01")

    delete "/api/loan_overrides/#{added}"
    assert_equal 80_000, payment_in("2027-01")
  end

  test "上書きの返済額がなければ 422" do
    post "/api/loans/#{loan.id}/overrides", params: { start_month: "2027-01" }, as: :json
    assert_equal({ "monthly_amount" => "毎月の返済額を入力してください" }, field_errors)
  end

  # ---- 繰上返済（API-62〜64） ----

  test "繰上返済を記録すると完済が早まり、消すと元に戻る" do
    get "/api/loans/#{loan.id}"
    before = body["summary"]["payoff_month"]

    post "/api/loans/#{loan.id}/prepayments",
         params: { paid_month: "2027-06", amount: 3_000_000, prepay_type: "shorten", target: "monthly", memo: "賞与から" },
         as: :json
    assert_response :created
    assert body["summary"]["payoff_month"] < before
    assert_equal "賞与から", body["prepayments"].last["memo"]

    delete "/api/loan_prepayments/#{body['prepayments'].last['id']}"
    assert_equal before, body["summary"]["payoff_month"]
  end

  test "残高以上の繰上返済は、残高の全部を払ったものとして計算する（一括で完済）" do
    post "/api/loans/#{loan.id}/prepayments",
         params: { paid_month: "2027-01", amount: 99_000_000, prepay_type: "shorten", target: "monthly" }, as: :json

    assert_response :created
    assert_equal [ "2027-01", 0 ], body["schedule"].last.values_at("month", "balance")
  end

  test "繰上返済の型・対象・金額が正しくなければ 422" do
    post "/api/loans/#{loan.id}/prepayments", params: { paid_month: "2027-01", amount: 0, prepay_type: "x", target: "y" },
                                              as: :json
    assert_equal %w[amount prepay_type target], field_errors.keys.sort
  end

  # ---- 試算（API-65） ----

  test "試算は、期間短縮型と返済額軽減型の両方を計算し、減る利息は利息の合計の差（保存しない）" do
    travel_to Date.current + 3 do
      get "/api/loans/#{loan.id}/simulation", params: { amount: 1_000_000, month: "2027-04" }
    end

    assert_response :ok
    assert_equal [ loan.id, 1_000_000, "2027-04" ], body.values_at("loan_id", "amount", "month")
    current = loan.calculator
    assert_equal current.payoff_month.strftime("%Y-%m"), body["current"]["payoff_month"]
    assert body["shorten"]["payoff_month"] < body["current"]["payoff_month"]
    assert_equal body["current"]["monthly_payment"], body["shorten"]["monthly_payment"]
    assert body["reduce"]["monthly_payment"] < body["current"]["monthly_payment"]
    assert_equal body["current"]["payoff_month"], body["reduce"]["payoff_month"]

    extra = LoanScheduleCalculator::Prepayment.new(paid_month: Date.new(2027, 4, 1), amount: 1_000_000,
                                                   prepay_type: "shorten", target: "monthly")
    assert_equal current.total_interest - LoanScheduleCalculator.new(loan, extra_prepayments: [ extra ]).total_interest,
                 body["shorten"]["interest_saved"]
    assert_equal 0, body["current"]["interest_saved"]
    assert_equal 1, loan.loan_prepayments.count
  end

  test "試算の金額が残高以上・時期が今月より前や完済より後なら 422" do
    get "/api/loans/#{loan.id}/simulation", params: { amount: 99_000_000, month: "2027-04" }
    assert_equal({ "amount" => "金額が残高を超えています" }, field_errors)

    [ "2026-01", "2070-01", "abc" ].each do |month|
      get "/api/loans/#{loan.id}/simulation", params: { amount: 1000, month: }
      assert_equal({ "month" => "時期は、今月から完済予定の月までの間で選んでください" }, field_errors)
    end

    get "/api/loans/#{loan.id}/simulation", params: { amount: "abc", month: "2027-04" }
    assert_equal({ "amount" => "金額を数字で入力してください" }, field_errors)
  end
end
