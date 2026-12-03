require "test_helper"

# 口座の API（API-22〜25）のテスト
class Api::AccountsControllerTest < ActionDispatch::IntegrationTest
  include LoginHelper

  setup { login }

  test "一覧は並び順で、非表示の口座は出さない" do
    accounts(:wife_living).update!(is_active: false)
    get "/api/accounts"

    assert_response :ok
    assert_equal [ "給与口座" ], response.parsed_body.map { |a| a["label"] }
    assert_equal %w[id member_id bank_name label is_active], response.parsed_body.first.keys
  end

  test "口座を作ると 201 で、並び順は一番うしろになる。前後の空白は取り除く" do
    post "/api/accounts", params: { bank_name: " □□銀行 ", label: "貯金口座", member_id: members(:wife).id }, as: :json

    assert_response :created
    assert_equal "□□銀行", response.parsed_body["bank_name"]
    account = Account.find(response.parsed_body["id"])
    assert_equal 3, account.sort_order
    assert account.is_active
  end

  test "入力が足りなければ 422 で、項目ごとに日本語のメッセージを返す" do
    post "/api/accounts", params: { bank_name: "", label: "", member_id: nil }, as: :json

    assert_response :unprocessable_content
    assert_equal({ "bank_name" => "銀行名を入力してください",
                   "label" => "呼び名を入力してください",
                   "member_id" => "名義を選んでください" }, field_errors)
  end

  test "口座を直せる。並び順・使用中かは画面から変えられない" do
    account = accounts(:husband_salary)
    patch "/api/accounts/#{account.id}", params: { label: "生活費口座", sort_order: 99, is_active: false }, as: :json

    assert_response :ok
    account.reload
    assert_equal "生活費口座", account.label
    assert_equal 1, account.sort_order
    assert account.is_active
  end

  test "ない口座を直そうとすると 404" do
    patch "/api/accounts/0", params: { label: "x" }, as: :json

    assert_response :not_found
    assert_equal "見つかりません", response.parsed_body["errors"].first["message"]
  end

  test "使われている口座を消すと、非表示になる（D-4 3-11）" do
    account = accounts(:husband_salary)
    delete "/api/accounts/#{account.id}"

    assert_response :no_content
    assert_not account.reload.is_active
  end

  test "使われていない口座を消すと、本当に消える（D-4 3-11）" do
    account = accounts(:wife_living)
    delete "/api/accounts/#{account.id}"

    assert_response :no_content
    assert_not Account.exists?(account.id)
  end

  test "非表示にした口座は、直すことも消すこともできない（404）" do
    account = accounts(:husband_salary)
    account.update!(is_active: false)

    patch "/api/accounts/#{account.id}", params: { label: "x" }, as: :json
    assert_response :not_found
    delete "/api/accounts/#{account.id}"
    assert_response :not_found
  end
end
