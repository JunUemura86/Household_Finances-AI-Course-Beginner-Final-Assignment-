require "test_helper"

# 保険の種類の API（API-35〜39）のテスト
class Api::InsuranceTypesControllerTest < ActionDispatch::IntegrationTest
  include LoginHelper

  setup { login }

  test "一覧は並び順で返す" do
    get "/api/insurance_types"

    assert_response :ok
    assert_equal %w[医療保険 自動車保険], response.parsed_body.map { |t| t["name"] }
    assert_equal %w[id name is_active], response.parsed_body.first.keys
  end

  test "作る・名前を変える。同じ名前は 422" do
    post "/api/insurance_types", params: { name: "がん保険" }, as: :json
    assert_response :created
    id = response.parsed_body["id"]

    patch "/api/insurance_types/#{id}", params: { name: "医療保険" }, as: :json
    assert_response :unprocessable_content
    assert_equal({ "name" => "種類名はすでに登録されています" }, field_errors)

    patch "/api/insurance_types/#{id}", params: { name: "学資保険" }, as: :json
    assert_response :ok
    assert_equal "学資保険", InsuranceType.find(id).name
  end

  test "使われている種類を消すと非表示、使われていなければ本当に消える（D-4 3-11）" do
    delete "/api/insurance_types/#{insurance_types(:medical).id}"
    assert_response :no_content
    assert_not insurance_types(:medical).reload.is_active

    unused = InsuranceType.create!(name: "がん保険")
    delete "/api/insurance_types/#{unused.id}"
    assert_response :no_content
    assert_not InsuranceType.exists?(unused.id)
  end

  test "並び順をまとめて保存する。非表示のものは含めない" do
    insurance_types(:medical).update!(is_active: false)
    added = InsuranceType.create!(name: "がん保険")
    ids = [ added.id, insurance_types(:car).id ]
    put "/api/insurance_types/order", params: { ids: }, as: :json

    assert_response :ok
    assert_equal %w[がん保険 自動車保険], response.parsed_body.map { |t| t["name"] }

    put "/api/insurance_types/order", params: { ids: ids + [ insurance_types(:medical).id ] }, as: :json
    assert_response :unprocessable_content
  end
end
