require "test_helper"

# ローンの API（API-51〜55）と、固定費との連動（D-4 3-10、D-6 2-1）のテスト
# テスト用のデータ：住宅ローン（夫）。起点 2026-10・残高 2,700万円・年0.475%・最終 2056-03・5年ルールあり
#   上書き 2026-11 から 80,000円、繰上返済 2026-12 に 100万円（期間短縮型）、固定費あり
class Api::LoansControllerTest < ActionDispatch::IntegrationTest
  include LoginHelper

  setup do
    login
    # 自動車のローンの固定費に使う費目（最初のデータにはあるが、テスト用のデータにはないので、ここで作る）
    Category.create!(name: "カーローン返済", kind: "expense")
  end

  def body = response.parsed_body

  def new_params(**overrides)
    { member_id: members(:wife).id, account_id: accounts(:wife_living).id, label: "マイカーローン", loan_type: "car",
      lender: "△△信販", original_principal: 2_400_000, final_month: "2031-12", base_month: "2026-12",
      base_balance: 2_400_000, base_bonus_balance: 0, repayment_method: "equal_payment", rate_type: "fixed",
      five_year_rule: false, next_review_month: nil, pay_day: 10, bonus_month_1: nil, bonus_month_2: nil,
      is_active: true, rate: 2.4 }.merge(overrides)
  end

  def created_loan = Loan.find(body["id"])

  # ---- API-51・52 ----

  test "一覧は、残高・進み具合・完済予定と、返済中のローンの残高の合計を返す" do
    travel_to Date.new(2026, 12, 20) do
      get "/api/loans"
    end

    assert_response :ok
    loan = body["loans"].first
    calculator = loans(:husband_housing).calculator
    assert_equal calculator.balance_after(Date.new(2026, 12, 1)), loan["balance"]
    assert_equal body["total_balance"], loan["balance"]
    assert_equal calculator.payoff_month.strftime("%Y-%m"), loan["payoff_month"]
    assert_equal [ "夫", "〇〇銀行 給与口座", "2026-10", "2056-03" ],
                 loan.values_at("member_name", "account_label", "base_month", "final_month")
  end

  test "詳細は、概要・金利・上書き・繰上返済・返済予定表を返す（D-4 4-7）" do
    travel_to Date.new(2026, 11, 15) do
      get "/api/loans/#{loans(:husband_housing).id}"
    end

    assert_response :ok
    assert_equal [ { "id" => loan_rates(:husband_housing_start).id, "start_month" => "2026-10", "rate" => 0.475 } ],
                 body["rates"]
    assert_equal 80_000, body["overrides"].first["monthly_amount"]
    assert_equal [ "2026-12", 1_000_000, "shorten", "monthly" ],
                 body["prepayments"].first.values_at("paid_month", "amount", "prepay_type", "target")

    november = body["schedule"].first
    assert_equal [ "2026-11", 80_000, true ], november.values_at("month", "payment", "is_overridden")
    assert_equal %w[balance interest is_bonus_month is_overridden month payment principal rate unpaid_interest],
                 november.keys.sort
    assert_equal({ "month" => "2026-11", "payment" => 80_000, "principal" => november["principal"],
                   "interest" => november["interest"] }, body["summary"]["this_month"])
    assert_equal [ november["balance"], 0.475 ], body["summary"].values_at("balance", "current_rate")
    # 進み具合：(3,000万円 − 今の残高) ÷ 3,000万円（小数は切り捨て）
    assert_equal ((30_000_000 - november["balance"]) * 100 / 30_000_000), body["summary"]["progress_rate"]
  end

  # ---- API-53〜55 と固定費 ----

  test "ローンを作ると、起点の月の金利が最初の1行になり、固定費もできる" do
    travel_to Date.new(2026, 12, 5) do
      post "/api/loans", params: new_params, as: :json
    end

    assert_response :created
    assert_equal [ [ "2026-12", 2.4 ] ], body["rates"].map { |r| r.values_at("start_month", "rate") }
    assert_equal 60, body["schedule"].size
    recurring = created_loan.recurring
    assert_equal [ "マイカーローン", nil, "カーローン返済", accounts(:wife_living).id, 1, 10, Date.new(2027, 1, 1) ],
                 [ recurring.name, recurring.amount, recurring.category.name, recurring.account_id,
                   recurring.cycle_months, recurring.pay_day, recurring.start_month ]
    assert_equal Date.new(2026, 12, 5), recurring.recorded_through
  end

  test "入力の間違いは 422（起点の月の金利がない・ボーナス分の残高があるのにボーナス月がない など）" do
    post "/api/loans", params: new_params(label: "", rate: nil, base_bonus_balance: 100_000, pay_day: 0), as: :json

    assert_response :unprocessable_content
    assert_equal({ "label" => "呼び名を入力してください", "pay_day" => "返済日は1以上にしてください",
                   "bonus_month_1" => "ボーナス返済月（1回目）は、ボーナス分の残高があるときは選んでください",
                   "initial_rate" => "起点の月の金利を入力してください" }, field_errors)
  end

  test "5年ルールは変動金利・元利均等のときだけ。最終返済月は起点の月より後" do
    post "/api/loans", params: new_params(loan_type: "housing", five_year_rule: true, next_review_month: "2031-12"),
                       as: :json
    assert_equal({ "five_year_rule" => "5年ルール・125%ルールは変動金利・元利均等のときだけ使えます" }, field_errors)

    post "/api/loans", params: new_params(final_month: "2026-11"), as: :json
    assert_equal({ "final_month" => "最終返済月は計算の起点の月以降にしてください" }, field_errors)
  end

  test "カーローンでは、5年ルールと元金均等は使えない" do
    post "/api/loans", params: new_params(rate_type: "variable", five_year_rule: true, next_review_month: "2031-12"),
                       as: :json
    assert_equal({ "five_year_rule" => "5年ルール・125%ルールはカーローンでは使えません（住宅ローンの決まりです）" }, field_errors)

    post "/api/loans", params: new_params(repayment_method: "equal_principal"), as: :json
    assert_equal({ "repayment_method" => "返済方法は、カーローンでは元利均等だけ選べます" }, field_errors)
  end

  test "費目がなければ、返済中のローンは保存できない" do
    categories(:housing_loan).update!(name: "家のローン")
    post "/api/loans", params: new_params(loan_type: "housing"), as: :json

    assert_response :unprocessable_content
    assert_match "「住宅ローン返済」という支出の費目が必要です", field_errors[nil]
  end

  test "借入条件を直すと、固定費も直り、返済予定表も計算し直される" do
    loan = loans(:husband_housing)
    patch "/api/loans/#{loan.id}", params: { label: "住宅ローン（夫・〇〇銀行）", pay_day: 5 }, as: :json

    assert_response :ok
    assert_equal [ "住宅ローン（夫・〇〇銀行）", 5 ], [ recurrings(:husband_housing_loan).reload.name, recurrings(:husband_housing_loan).pay_day ]
  end

  test "返済中を外すと固定費は消える" do
    loan = loans(:husband_housing)
    recurring_id = recurrings(:husband_housing_loan).id
    patch "/api/loans/#{loan.id}", params: { is_active: false }, as: :json

    assert_response :ok
    assert_not Recurring.exists?(recurring_id)
  end

  test "消すと、金利・上書き・繰上返済・固定費も一緒に消える" do
    loan = loans(:husband_housing)

    assert_difference({ "Loan.count" => -1, "LoanRate.count" => -1, "LoanOverride.count" => -1,
                        "LoanPrepayment.count" => -1, "Recurring.count" => -1 }) do
      delete "/api/loans/#{loan.id}"
    end
    assert_response :no_content
  end
end
