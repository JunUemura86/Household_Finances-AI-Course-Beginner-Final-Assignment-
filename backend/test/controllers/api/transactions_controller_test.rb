require "test_helper"

# 収支の API（API-01〜04）のテスト
class Api::TransactionsControllerTest < ActionDispatch::IntegrationTest
  include LoginHelper

  setup { login }

  def body = response.parsed_body

  def new_params(**overrides)
    { date: "2026-11-03", kind: "expense", amount: 3000, payee: "△△ドラッグ",
      account_id: nil, card_id: cards(:husband_rakuten).id, memo: "",
      items: [ { category_id: categories(:daily).id, amount: nil } ] }.merge(overrides)
  end

  # ---- API-01 ----

  test "その月の収支を、日付の新しい順に D-4 4-2 の形で返す" do
    get "/api/transactions", params: { month: "2026-10" }

    assert_response :ok
    assert_equal "2026-10", body["month"]
    assert_equal %w[電気代 給与 〇〇スーパー], body["transactions"].map { |t| t["payee"] }

    supermarket = body["transactions"].last
    assert_equal({ "id" => transactions(:supermarket).id, "date" => "2026-10-10", "kind" => "expense",
                   "amount" => 5000, "payee" => "〇〇スーパー", "account_id" => nil,
                   "card_id" => cards(:husband_rakuten).id, "payment_label" => "夫の楽天カード",
                   "member_id" => members(:husband).id, "memo" => "", "source" => "csv",
                   "items" => [
                     { "category_id" => categories(:food).id, "category_name" => "食費",
                       "amount" => nil, "computed_amount" => 4000 },
                     { "category_id" => categories(:daily).id, "category_name" => "日用品",
                       "amount" => 1000, "computed_amount" => 1000 }
                   ] }, supermarket)
  end

  test "ほかの月の収支は返さない" do
    get "/api/transactions", params: { month: "2026-11" }

    assert_equal [], body["transactions"]
  end

  test "名義で絞ると、その名義の口座・カードの収支だけを返す" do
    post "/api/transactions", params: new_params(card_id: nil, account_id: accounts(:wife_living).id, date: "2026-10-05"), as: :json

    get "/api/transactions", params: { month: "2026-10", member_id: members(:wife).id }
    assert_equal [ "△△ドラッグ" ], body["transactions"].map { |t| t["payee"] }

    get "/api/transactions", params: { month: "2026-10", member_id: members(:husband).id }
    assert_equal 3, body["transactions"].size
  end

  test "月・名義の指定が正しくなければ 422" do
    [ {}, { month: "2026-13" }, { month: "202610" } ].each do |query|
      get "/api/transactions", params: query
      assert_response :unprocessable_content
      assert_equal({ "month" => "月を正しく指定してください" }, field_errors)
    end

    get "/api/transactions", params: { month: "2026-10", member_id: "abc" }
    assert_response :unprocessable_content
  end

  test "ログインしていなければ 401" do
    delete "/api/session"
    get "/api/transactions", params: { month: "2026-10" }

    assert_response :unauthorized
  end

  # ---- API-02 ----

  test "収支を作ると 201 で、記録のしかたは手入力になる" do
    post "/api/transactions", params: new_params(
      items: [ { category_id: categories(:food).id, amount: nil }, { category_id: categories(:daily).id, amount: 800 } ],
      source: "csv"
    ), as: :json

    assert_response :created
    assert_equal "manual", body["source"]
    assert_equal [ 2200, 800 ], body["items"].map { |i| i["computed_amount"] }
    assert_equal "夫の楽天カード", body["payment_label"]
  end

  test "入力の間違いは 422 で、項目ごとに返す" do
    post "/api/transactions", params: new_params(date: "", amount: nil, items: []), as: :json

    assert_response :unprocessable_content
    assert_equal({ "date" => "日付を入力してください",
                   "amount" => "金額を入力してください",
                   "items" => "費目を選んでください" }, field_errors)
  end

  test "口座とカードの両方を選ぶと 422（項目に結び付かないので field なし）" do
    post "/api/transactions", params: new_params(account_id: accounts(:husband_salary).id), as: :json

    assert_response :unprocessable_content
    assert_equal({ nil => "口座かカードのどちらか一方を選んでください" }, field_errors)
  end

  # ---- API-03 ----

  test "手入力の収支を直せる。費目を送らなければ費目はそのまま" do
    transaction = transactions(:october_salary)
    patch "/api/transactions/#{transaction.id}", params: { amount: 260_000, memo: "昇給" }, as: :json

    assert_response :ok
    assert_equal 260_000, body["amount"]
    assert_equal "昇給", body["memo"]
    assert_equal [ { "category_id" => categories(:salary).id, "category_name" => "給与",
                     "amount" => nil, "computed_amount" => 260_000 } ], body["items"]
  end

  test "費目を付け直せる" do
    transaction = transactions(:supermarket)
    patch "/api/transactions/#{transaction.id}",
          params: { items: [ { category_id: categories(:daily).id, amount: nil } ] }, as: :json

    assert_response :ok
    assert_equal [ "日用品" ], body["items"].map { |i| i["category_name"] }
    assert_equal 1, transaction.transaction_items.count
  end

  test "CSV の収支の金額を直そうとすると 422（D-6 3-6）" do
    patch "/api/transactions/#{transactions(:supermarket).id}", params: { amount: 1 }, as: :json

    assert_response :unprocessable_content
    assert_equal({ "amount" => "金額は、CSV から取り込んだ収支では直せません" }, field_errors)
    assert_equal 5000, transactions(:supermarket).reload.amount
  end

  test "ない収支を直そうとすると 404" do
    patch "/api/transactions/0", params: { memo: "x" }, as: :json

    assert_response :not_found
  end

  # ---- API-04 ----

  test "収支を消すと 204 で、費目も一緒に消える" do
    transaction = transactions(:supermarket)

    assert_difference("TransactionItem.count", -2) do
      delete "/api/transactions/#{transaction.id}"
    end
    assert_response :no_content
    assert_not Transaction.exists?(transaction.id)
  end

  # ---- API-66 ----

  test "選んだ収支をまとめて消し、消した件数を返す。費目も一緒に消える" do
    ids = [ transactions(:supermarket).id, transactions(:october_salary).id ]

    # 〇〇スーパーは費目が2つ、給与は1つ
    assert_difference({ "Transaction.count" => -2, "TransactionItem.count" => -3 }) do
      post "/api/transactions/bulk_destroy", params: { ids: }, as: :json
    end
    assert_response :ok
    assert_equal({ "deleted_count" => 2 }, body)
    assert Transaction.exists?(transactions(:electricity_october).id)
  end

  test "すでに消えている番号は飛ばす" do
    post "/api/transactions/bulk_destroy", params: { ids: [ transactions(:supermarket).id, 0 ] }, as: :json

    assert_response :ok
    assert_equal 1, body["deleted_count"]
  end

  test "1件も選んでいなければ 422" do
    [ {}, { ids: [] }, { ids: [ "abc" ] } ].each do |params|
      post "/api/transactions/bulk_destroy", params:, as: :json
      assert_response :unprocessable_content
      assert_equal({ "ids" => "消す収支を選んでください" }, field_errors)
    end
  end

  test "途中で消せないものがあれば、何も消さない" do
    ids = [ transactions(:supermarket).id, transactions(:october_salary).id ]
    # テストの間だけ、給与の収支を消せないようにする
    refuse = ->(transaction) { throw :abort if transaction.payee == "給与" }
    Transaction.before_destroy(refuse)

    assert_no_difference("Transaction.count") do
      assert_raises(ActiveRecord::RecordNotDestroyed) do
        post "/api/transactions/bulk_destroy", params: { ids: }, as: :json
      end
    end
  ensure
    Transaction.skip_callback(:destroy, :before, refuse)
  end
end
