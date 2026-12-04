require "test_helper"

# 固定費の API（API-10〜13）のテスト
class Api::RecurringsControllerTest < ActionDispatch::IntegrationTest
  include LoginHelper

  setup { login }

  def body = response.parsed_body

  def new_params(**overrides)
    { name: "水道代", amount: 4000, category_id: categories(:utility).id, account_id: accounts(:wife_living).id,
      cycle_months: 2, pay_day: 20, start_month: "2026-12", end_month: nil }.merge(overrides)
  end

  test "一覧は、保険・ローンから作られたものも含めて返す。費目名・口座の呼び名・年月も付ける" do
    get "/api/recurrings"

    assert_response :ok
    assert_equal [ "電気代", "〇〇医療保険", "住宅ローン（夫）" ].sort, body.map { |r| r["name"] }.sort
    electricity = body.find { |r| r["name"] == "電気代" }
    assert_equal({ "id" => recurrings(:electricity).id, "name" => "電気代", "amount" => 8000,
                   "category_id" => categories(:utility).id, "account_id" => accounts(:husband_salary).id,
                   "cycle_months" => 1, "pay_day" => 27, "insurance_id" => nil, "loan_id" => nil,
                   "category_name" => "水道・光熱費", "account_label" => "〇〇銀行 給与口座",
                   "start_month" => "2026-01", "end_month" => nil }, electricity)
    assert_nil body.find { |r| r["name"] == "住宅ローン（夫）" }["amount"]
  end

  test "固定費を作ると 201。どの日まで記録したかは、作った日になる" do
    travel_to Date.new(2026, 12, 5) do
      post "/api/recurrings", params: new_params(end_month: "2027-11"), as: :json
    end

    assert_response :created
    assert_equal [ "2026-12", "2027-11" ], body.values_at("start_month", "end_month")
    recurring = Recurring.find(body["id"])
    assert_equal Date.new(2026, 12, 5), recurring.recorded_through
    assert_equal Date.new(2026, 12, 1), recurring.start_month
  end

  test "入力の間違いは 422 で、項目ごとに返す" do
    post "/api/recurrings", params: new_params(name: "", amount: 0, category_id: nil, pay_day: 32,
                                               start_month: "2026-13"), as: :json

    assert_response :unprocessable_content
    assert_equal %w[name amount category_id pay_day start_month].sort, field_errors.keys.sort
  end

  test "終了月が開始月より前なら 422。収入の費目・消した口座も 422" do
    post "/api/recurrings", params: new_params(end_month: "2026-11"), as: :json
    assert_equal({ "end_month" => "終了月は開始月以降にしてください" }, field_errors)

    post "/api/recurrings", params: new_params(category_id: categories(:salary).id), as: :json
    assert_equal({ "category_id" => "費目は支出の費目を選んでください" }, field_errors)

    accounts(:wife_living).update!(is_active: false)
    post "/api/recurrings", params: new_params, as: :json
    assert_equal({ "account_id" => "引き落とし口座は、消したものを選べません" }, field_errors)
  end

  test "固定費を直せる。すでに付いている消した口座はそのまま残せる" do
    recurring = recurrings(:electricity)
    accounts(:husband_salary).update!(is_active: false)

    patch "/api/recurrings/#{recurring.id}", params: { amount: 9000, end_month: "2027-03" }, as: :json

    assert_response :ok
    assert_equal [ 9000, "2027-03" ], body.values_at("amount", "end_month")
  end

  test "終了月を空にできる" do
    recurring = recurrings(:electricity)
    recurring.update!(end_month: Date.new(2027, 3, 1))

    patch "/api/recurrings/#{recurring.id}", params: { end_month: nil }, as: :json
    assert_nil recurring.reload.end_month
  end

  test "消すと 204 で、それまでに記録された収支は残る（固定費とのつながりだけ空になる）" do
    recurring = recurrings(:electricity)
    delete "/api/recurrings/#{recurring.id}"

    assert_response :no_content
    assert_not Recurring.exists?(recurring.id)
    assert_nil transactions(:electricity_october).reload.recurring_id
  end

  test "保険・ローンから作られた固定費は、直す・消すと 422" do
    patch "/api/recurrings/#{recurrings(:medical_insurance).id}", params: { amount: 1 }, as: :json
    assert_response :unprocessable_content
    assert_equal({ nil => "保険から作られた固定費は、保険の画面で直してください" }, field_errors)

    delete "/api/recurrings/#{recurrings(:husband_housing_loan).id}"
    assert_response :unprocessable_content
    assert_equal({ nil => "ローンから作られた固定費は、ローンの画面で直してください" }, field_errors)
    assert Recurring.exists?(recurrings(:husband_housing_loan).id)
  end
end
