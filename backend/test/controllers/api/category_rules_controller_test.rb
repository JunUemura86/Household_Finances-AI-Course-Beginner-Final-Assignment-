require "test_helper"

# 振り分けルールの API（API-40〜42）のテスト
class Api::CategoryRulesControllerTest < ActionDispatch::IntegrationTest
  include LoginHelper

  setup { login }

  test "一覧を返す" do
    get "/api/category_rules"

    assert_response :ok
    assert_equal [ { "id" => category_rules(:supermarket).id, "keyword" => "〇〇スーパー",
                     "category_id" => categories(:food).id } ], response.parsed_body
  end

  test "キーワードと費目を直せる" do
    rule = category_rules(:supermarket)
    patch "/api/category_rules/#{rule.id}", params: { keyword: " △△スーパー ", category_id: categories(:daily).id }, as: :json

    assert_response :ok
    rule.reload
    assert_equal "△△スーパー", rule.keyword
    assert_equal categories(:daily), rule.category
  end

  test "同じキーワード・空のキーワード・ない費目は 422" do
    CategoryRule.create!(keyword: "コンビニ〇〇", category: categories(:food))
    rule = category_rules(:supermarket)

    patch "/api/category_rules/#{rule.id}", params: { keyword: "コンビニ〇〇" }, as: :json
    assert_equal({ "keyword" => "キーワードはすでに登録されています" }, field_errors)

    patch "/api/category_rules/#{rule.id}", params: { keyword: "", category_id: 0 }, as: :json
    assert_response :unprocessable_content
    assert_equal({ "keyword" => "キーワードを入力してください",
                   "category_id" => "振り分け先の費目を選んでください" }, field_errors)
  end

  test "消せる。作る API はない" do
    rule = category_rules(:supermarket)
    delete "/api/category_rules/#{rule.id}"

    assert_response :no_content
    assert_not CategoryRule.exists?(rule.id)

    post "/api/category_rules", params: { keyword: "x" }, as: :json
    assert_response :not_found
  end
end
