require "test_helper"

# 費目の API（API-30〜34）のテスト
class Api::CategoriesControllerTest < ActionDispatch::IntegrationTest
  include LoginHelper

  setup { login }

  def names
    response.parsed_body.map { |c| c["name"] }
  end

  test "一覧は並び順で、非表示の費目は出さない" do
    categories(:daily).update!(is_active: false)
    get "/api/categories"

    assert_response :ok
    assert_equal %w[食費 水道・光熱費 住宅ローン返済 保険料 給与], names
    assert_equal %w[id name kind is_active], response.parsed_body.first.keys
  end

  test "費目を作ると 201 で、並び順は一番うしろになる" do
    post "/api/categories", params: { name: " 外食 ", kind: "expense" }, as: :json

    assert_response :created
    assert_equal "外食", response.parsed_body["name"]
    assert_equal 22, Category.find(response.parsed_body["id"]).sort_order
  end

  test "使用中で同じ種類に同じ名前があれば 422。種類が違えば作れる" do
    post "/api/categories", params: { name: "食費", kind: "expense" }, as: :json
    assert_response :unprocessable_content
    assert_equal({ "name" => "費目名はすでに登録されています" }, field_errors)

    post "/api/categories", params: { name: "食費", kind: "income" }, as: :json
    assert_response :created
  end

  test "非表示にした費目と同じ名前なら、作り直せる" do
    categories(:food).update!(is_active: false)
    post "/api/categories", params: { name: "食費", kind: "expense" }, as: :json

    assert_response :created
  end

  test "名前が空・収入か支出かが正しくなければ 422" do
    post "/api/categories", params: { name: "", kind: "other" }, as: :json

    assert_response :unprocessable_content
    assert_equal({ "name" => "費目名を入力してください",
                   "kind" => "収入か支出かの選び方が正しくありません" }, field_errors)
  end

  test "名前を変えられる。収入か支出かは変えられない" do
    category = categories(:food)
    patch "/api/categories/#{category.id}", params: { name: "食料品", kind: "income" }, as: :json

    assert_response :ok
    category.reload
    assert_equal "食料品", category.name
    assert category.expense?
  end

  test "使われている費目を消すと非表示、使われていなければ本当に消える（D-4 3-11）" do
    delete "/api/categories/#{categories(:food).id}"
    assert_response :no_content
    assert_not categories(:food).reload.is_active

    unused = Category.create!(name: "外食", kind: "expense")
    delete "/api/categories/#{unused.id}"
    assert_response :no_content
    assert_not Category.exists?(unused.id)
  end

  test "費目を消すと、その費目への振り分けルールも消える（非表示になるときも）" do
    rule = category_rules(:supermarket)
    delete "/api/categories/#{categories(:food).id}"

    assert_not categories(:food).reload.is_active
    assert_not CategoryRule.exists?(rule.id)
  end

  test "振り分けルールだけで使われている費目は、ルールと一緒に本当に消える" do
    category = Category.create!(name: "コンビニ", kind: "expense")
    rule = CategoryRule.create!(keyword: "コンビニ〇〇", category:)
    delete "/api/categories/#{category.id}"

    assert_not Category.exists?(category.id)
    assert_not CategoryRule.exists?(rule.id)
  end

  test "並び順をまとめて保存し、保存したあとの一覧を返す" do
    ids = Category.active.order(:sort_order).ids.reverse
    put "/api/categories/order", params: { ids: }, as: :json

    assert_response :ok
    assert_equal ids, response.parsed_body.map { |c| c["id"] }
    assert_equal (1..ids.size).to_a, Category.where(id: ids).in_order_of(:id, ids).pluck(:sort_order)
  end

  test "並べる番号が今の一覧とそろっていなければ 422 で、並び順は変えない" do
    ids = Category.active.order(:sort_order).ids
    before = Category.order(:id).pluck(:sort_order)

    [ ids.drop(1), ids + [ 0 ], ids.drop(1) + [ ids.second ], nil ].each do |bad_ids|
      put "/api/categories/order", params: { ids: bad_ids }, as: :json
      assert_response :unprocessable_content
    end
    assert_equal before, Category.order(:id).pluck(:sort_order)
  end
end
