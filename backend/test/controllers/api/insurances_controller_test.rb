require "test_helper"

# 保険の API（API-43〜47）と、固定費との連動（D-4 3-10、D-6 2-1）のテスト
# テスト用のデータ：
# - 〇〇医療保険：口座払い・毎月 3,000円・引き落とし日 26日（固定費あり）
# - △△自動車保険：カード払い・毎年 40,000円・次の更新日 2027-04-01
class Api::InsurancesControllerTest < ActionDispatch::IntegrationTest
  include LoginHelper

  setup { login }

  def body = response.parsed_body

  def new_params(**overrides)
    { insurance_type_id: insurance_types(:medical).id, company: "□□生命", product_name: "□□がん保険",
      contractor_member_id: members(:wife).id, insured_name: "妻", beneficiary_name: "", purpose: "がんの治療費",
      coverage_period: "終身", start_date: "2025-07-15", renewal_date: nil, maturity_date: nil,
      premium: 2400, premium_cycle_months: 1, payment_account_id: accounts(:wife_living).id, pay_day: 27,
      payment_card_id: nil, memo: "", is_active: true,
      coverages: [ { name: "がん診断給付金", amount: 1_000_000, unit: "一時金", note: "" } ] }.merge(overrides)
  end

  def created_insurance = Insurance.find(body["id"])

  # ---- API-43・44 ----

  test "一覧は加入中の保険料を月あたりに直して合計し、名前・支払いの呼び名・あと何日も付ける" do
    insurances(:car).update!(renewal_date: Date.current + 22)
    get "/api/insurances"

    assert_response :ok
    assert_equal 3000 + 3333, body["total_monthly_premium"]
    car = body["insurances"].find { |i| i["product_name"] == "△△自動車保険" }
    assert_equal [ "自動車保険", "妻", 3333, "夫の楽天カード", 22, nil ],
                 car.values_at("insurance_type_name", "contractor_name", "monthly_premium", "payment_label",
                               "renewal_days_left", "maturity_days_left")
    medical = body["insurances"].find { |i| i["product_name"] == "〇〇医療保険" }
    assert_equal "〇〇銀行 給与口座", medical["payment_label"]
  end

  test "解約した保険も一覧に出すが、保険料の合計には入れない" do
    insurances(:car).update!(is_active: false)
    get "/api/insurances"

    assert_equal 2, body["insurances"].size
    assert_equal 3000, body["total_monthly_premium"]
  end

  test "詳細には保障内容と PDF の一覧が付く" do
    get "/api/insurances/#{insurances(:medical).id}"

    assert_response :ok
    assert_equal [ { "name" => "入院給付金", "amount" => 5000, "unit" => "1日あたり", "note" => "60日まで" } ],
                 body["coverages"]
    assert_equal [], body["pdfs"]
  end

  # ---- API-45〜47 と固定費 ----

  test "口座から払う保険を作ると、固定費もできる" do
    travel_to Date.new(2026, 12, 5) do
      post "/api/insurances", params: new_params, as: :json
    end

    assert_response :created
    recurring = created_insurance.recurring
    assert_equal [ "□□がん保険", 2400, "保険料", accounts(:wife_living).id, 1, 27, Date.new(2025, 7, 1), nil ],
                 [ recurring.name, recurring.amount, recurring.category.name, recurring.account_id,
                   recurring.cycle_months, recurring.pay_day, recurring.start_month, recurring.end_month ]
    # 登録した日より前の分は記録しない
    assert_equal Date.new(2026, 12, 5), recurring.recorded_through
    assert_equal [ "がん診断給付金" ], body["coverages"].map { |c| c["name"] }
  end

  test "毎年払いなら固定費も毎年（契約日の月）" do
    post "/api/insurances", params: new_params(premium: 30_000, premium_cycle_months: 12), as: :json

    assert_equal [ 12, Date.new(2025, 7, 1) ], [ created_insurance.recurring.cycle_months, created_insurance.recurring.start_month ]
  end

  test "カード払い・一括払い済みの保険は、固定費を作らない" do
    post "/api/insurances", params: new_params(payment_account_id: nil, pay_day: nil,
                                               payment_card_id: cards(:husband_rakuten).id), as: :json
    assert_nil created_insurance.recurring

    post "/api/insurances", params: new_params(payment_account_id: nil, pay_day: nil, premium_cycle_months: 0), as: :json
    assert_response :created
    assert_nil created_insurance.recurring
  end

  test "保険料を直すと固定費も直る。どの日まで記録したかはそのまま" do
    insurance = insurances(:medical)
    patch "/api/insurances/#{insurance.id}", params: { premium: 3500, pay_day: 10 }, as: :json

    assert_response :ok
    recurring = recurrings(:medical_insurance).reload
    assert_equal [ 3500, 10, Date.new(2026, 10, 26) ], [ recurring.amount, recurring.pay_day, recurring.recorded_through ]
  end

  test "カード払いにすると固定費は消え、記録済みの収支は残る" do
    insurance = insurances(:medical)
    recurring_id = recurrings(:medical_insurance).id
    patch "/api/insurances/#{insurance.id}", params: { payment_account_id: nil, pay_day: nil,
                                                       payment_card_id: cards(:husband_rakuten).id }, as: :json

    assert_response :ok
    assert_not Recurring.exists?(recurring_id)
  end

  test "解約すると固定費は消え、加入中に戻すとその日からの固定費を作り直す" do
    insurance = insurances(:medical)
    patch "/api/insurances/#{insurance.id}", params: { is_active: false }, as: :json
    assert_nil insurance.reload.recurring

    # ログインの期限（最後に使ってから30日）を過ぎないよう、時計は10日だけ進める
    later = Date.current + 10
    travel_to later do
      patch "/api/insurances/#{insurance.id}", params: { is_active: true }, as: :json
    end
    assert_equal later, insurance.reload.recurring.recorded_through
  end

  test "費目「保険料」がなければ、口座から払う保険は保存できない。すでに固定費があれば、名前を変えても止まらない" do
    categories(:insurance_premium).update!(name: "保険の掛け金")

    post "/api/insurances", params: new_params, as: :json
    assert_response :unprocessable_content
    assert_match "「保険料」という支出の費目が必要です", field_errors[nil]
    assert_equal 2, Insurance.count

    patch "/api/insurances/#{insurances(:medical).id}", params: { premium: 3100 }, as: :json
    assert_response :ok
    assert_equal "保険の掛け金", recurrings(:medical_insurance).reload.category.name
  end

  test "保障内容をまるごと置き換える。送らなければそのまま" do
    insurance = insurances(:medical)
    patch "/api/insurances/#{insurance.id}", params: { memo: "見直し予定" }, as: :json
    assert_equal 1, insurance.insurance_coverages.count

    patch "/api/insurances/#{insurance.id}", params: { coverages: [
      { name: "手術給付金", amount: 100_000, unit: "1回あたり", note: "" },
      { name: "通院給付金", amount: nil, unit: "", note: "" }
    ] }, as: :json
    assert_equal [ "手術給付金", "通院給付金" ], body["coverages"].map { |c| c["name"] }
    assert_equal 2, insurance.insurance_coverages.count
  end

  test "入力の間違いは 422" do
    post "/api/insurances", params: new_params(company: "", purpose: "", pay_day: nil,
                                               coverages: [ { name: "", amount: 100 } ]), as: :json

    assert_response :unprocessable_content
    assert_equal({ "company" => "保険会社を入力してください", "purpose" => "加入目的を入力してください",
                   "pay_day" => "引き落とし日を入力してください",
                   "coverages" => "保障内容の名前を入力してください" }, field_errors)

    post "/api/insurances", params: new_params(coverages: [ { name: "入院", amount: "abc" } ]), as: :json
    assert_equal({ "coverages" => "保障内容の金額は数字で入力してください" }, field_errors)

    post "/api/insurances", params: new_params(coverages: [ { name: "入院", note: "あ" * 256 } ]), as: :json
    assert_equal({ "coverages" => "保障内容の文字が長すぎます（255文字まで）" }, field_errors)
  end

  test "口座とカードの両方・消した保険の種類は 422" do
    post "/api/insurances", params: new_params(payment_card_id: cards(:husband_rakuten).id), as: :json
    assert_match "どちらか一方", field_errors[nil]

    insurance_types(:car).update_columns(is_active: false)
    post "/api/insurances", params: new_params(insurance_type_id: insurance_types(:car).id), as: :json
    assert_equal({ "insurance_type_id" => "種類は、消したものを選べません" }, field_errors)
  end

  test "消すと、保障内容と固定費も一緒に消える" do
    insurance = insurances(:medical)

    assert_difference({ "Insurance.count" => -1, "InsuranceCoverage.count" => -1, "Recurring.count" => -1 }) do
      delete "/api/insurances/#{insurance.id}"
    end
    assert_response :no_content
  end

  test "ない保険は 404" do
    get "/api/insurances/0"
    assert_response :not_found
  end
end
