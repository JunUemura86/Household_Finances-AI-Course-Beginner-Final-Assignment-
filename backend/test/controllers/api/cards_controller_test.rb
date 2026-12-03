require "test_helper"

# カードの API（API-26〜29）のテスト
class Api::CardsControllerTest < ActionDispatch::IntegrationTest
  include LoginHelper

  setup { login }

  def card_params(**overrides)
    { label: "妻の楽天カード", company: "rakuten", member_id: members(:wife).id,
      debit_account_id: accounts(:wife_living).id }.merge(overrides)
  end

  test "一覧を返し、非表示のカードは出さない" do
    get "/api/cards"
    assert_equal [ "夫の楽天カード" ], response.parsed_body.map { |c| c["label"] }
    assert_equal %w[id member_id company label debit_account_id is_active], response.parsed_body.first.keys

    cards(:husband_rakuten).update!(is_active: false)
    get "/api/cards"
    assert_equal [], response.parsed_body
  end

  test "カードを作ると 201" do
    post "/api/cards", params: card_params, as: :json

    assert_response :created
    assert_equal "rakuten", response.parsed_body["company"]
    assert_equal accounts(:wife_living).id, response.parsed_body["debit_account_id"]
  end

  test "入力が足りない・決まっていないカード会社は 422" do
    post "/api/cards", params: card_params(label: " ", company: "visa", member_id: nil, debit_account_id: nil), as: :json

    assert_response :unprocessable_content
    assert_equal({ "label" => "呼び名を入力してください",
                   "company" => "カード会社の選び方が正しくありません",
                   "member_id" => "名義を選んでください",
                   "debit_account_id" => "引き落とし口座を選んでください" }, field_errors)
  end

  test "カードを直せる" do
    card = cards(:husband_rakuten)
    patch "/api/cards/#{card.id}", params: { debit_account_id: accounts(:wife_living).id }, as: :json

    assert_response :ok
    assert_equal accounts(:wife_living).id, card.reload.debit_account_id
  end

  test "使われているカードを消すと、非表示になる（D-4 3-11）" do
    card = cards(:husband_rakuten)
    delete "/api/cards/#{card.id}"

    assert_response :no_content
    assert_not card.reload.is_active
  end

  test "使われていないカードを消すと、本当に消える（D-4 3-11）" do
    post "/api/cards", params: card_params, as: :json
    id = response.parsed_body["id"]
    delete "/api/cards/#{id}"

    assert_response :no_content
    assert_not Card.exists?(id)
  end

  test "非表示のカードの引き落とし口座は「使われている」ので、消しても非表示になる" do
    account = Account.create!(member: members(:wife), bank_name: "□□銀行", label: "カード用")
    card = Card.create!(member: members(:wife), company: "rakuten", label: "妻の楽天カード", debit_account: account)
    card.update!(is_active: false)

    delete "/api/accounts/#{account.id}"

    assert_response :no_content
    assert_not account.reload.is_active
  end
end
