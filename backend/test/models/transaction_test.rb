require "test_helper"

# T-07 収支の入力チェック（D-8 ②）
class TransactionTest < ActiveSupport::TestCase
  def build_transaction(**attrs)
    transaction = Transaction.new({ date: Date.new(2026, 11, 3), kind: "expense", amount: 3000,
                                    payee: "〇〇スーパー", account: accounts(:wife_living), source: "manual" }.merge(attrs))
    transaction.transaction_items.build(category: categories(:food), sort_order: 1)
    transaction
  end

  test "テスト用のデータは正しい" do
    assert transactions(:supermarket).valid?
    assert transactions(:electricity_october).valid?
  end

  test "費目と一緒なら保存でき、費目から収支をたどれる" do
    transaction = build_transaction
    transaction.save!

    assert_equal transaction, transaction.transaction_items.first.parent_transaction
  end

  test "費目が1つもなければ止める（要件定義書 T-07）" do
    transaction = build_transaction
    transaction.transaction_items = []

    assert_not transaction.valid?
    assert_includes transaction.errors.full_messages, "費目を選んでください"
  end

  test "口座とカードは、どちらか一方だけ（D-5 3-4）" do
    both = build_transaction(card: cards(:husband_rakuten))
    neither = build_transaction(account: nil)

    [ both, neither ].each do |transaction|
      assert_not transaction.valid?
      assert_includes transaction.errors.full_messages, "口座かカードのどちらか一方を選んでください"
    end
  end

  test "返金はマイナスの支出として入れられる" do
    assert build_transaction(amount: -500).valid?
  end

  test "記録のしかたは、決まったコード（manual・csv・recurring）だけ" do
    transaction = build_transaction(source: "no_such_source")

    assert_not transaction.valid?
    assert_includes transaction.errors.full_messages, "記録のしかたの選び方が正しくありません"
  end

  test "同じ固定費・同じ日付の収支は1つだけ" do
    transaction = build_transaction(date: Date.new(2026, 10, 27), source: "recurring", recurring: recurrings(:electricity))

    assert_not transaction.valid?
    assert_includes transaction.errors.full_messages, "日付はすでに登録されています"
  end

  test "固定費のない収支は、同じ日付でもいくつでも入れられる" do
    build_transaction.save!

    assert build_transaction.valid?
  end

  test "固定費を消すと、記録された収支は残り、固定費のつながりだけが空になる（D-5 3-2）" do
    recurrings(:electricity).delete

    assert_nil transactions(:electricity_october).reload.recurring_id
  end

  test "収支を消すと、収支の費目も一緒に消える" do
    assert_difference("TransactionItem.count", -2) { transactions(:supermarket).destroy }
  end

  # ---- 費目ごとの金額の分け方（T-11、D-8 ①） ----

  def with_items(amount, list, kind: "expense")
    transaction = build_transaction(amount:, kind:)
    transaction.transaction_items = []
    transaction.assign_items(list)
    transaction
  end

  def food = categories(:food).id
  def daily = categories(:daily).id
  def utility = categories(:utility).id

  test "費目が1つなら、全部その費目" do
    assert_equal [ 3000 ], with_items(3000, [ { category_id: food } ]).computed_item_amounts
  end

  test "2つ目以降に金額がなければ均等に分け、端数は最初の費目に入れる" do
    transaction = with_items(1000, [ { category_id: food }, { category_id: daily }, { category_id: utility } ])

    assert_equal [ 334, 333, 333 ], transaction.computed_item_amounts
  end

  test "返金（マイナス）も、0 に近い方へ切り捨てて分け、端数は最初の費目に入れる" do
    transaction = with_items(-1000, [ { category_id: food }, { category_id: daily }, { category_id: utility } ])

    assert_equal [ -334, -333, -333 ], transaction.computed_item_amounts
  end

  test "2つ目以降に金額があれば、最初の費目は残り" do
    transaction = with_items(5000, [ { category_id: food }, { category_id: daily, amount: 1000 }, { category_id: utility, amount: 1500 } ])

    assert_equal [ 2500, 1000, 1500 ], transaction.computed_item_amounts
  end

  test "最初の費目に金額を送っても、持たない（いつも残りになる）" do
    transaction = with_items(5000, [ { category_id: food, amount: 4000 }, { category_id: daily, amount: 1000 } ])

    assert_nil transaction.items.first.amount
    assert transaction.valid?
  end

  test "テスト用のデータ（スーパーで日用品 1,000円、食費は残り）の金額" do
    assert_equal [ 4000, 1000 ], transactions(:supermarket).computed_item_amounts
  end

  # ---- 費目の入力チェック（D-4 4-3） ----

  def assert_item_error(transaction, message)
    assert_not transaction.valid?
    assert_equal [ message ], transaction.errors.full_messages_for(:items)
  end

  test "同じ費目が2回あれば止める" do
    assert_item_error with_items(3000, [ { category_id: food }, { category_id: food } ]), "同じ費目が重なっています"
  end

  test "ない費目は止める" do
    assert_item_error with_items(3000, [ { category_id: 0 } ]), "費目を選んでください"
  end

  test "2つ目以降で、金額が入っているものと空のものが混ざっていれば止める" do
    transaction = with_items(5000, [ { category_id: food }, { category_id: daily, amount: 1000 }, { category_id: utility } ])

    assert_item_error transaction, "2つ目以降の費目は、金額をすべて入れるか、すべて空にしてください"
  end

  test "2つ目以降の金額の合計が、全体の金額を超えていれば止める。ちょうど同じならよい" do
    assert_item_error with_items(1000, [ { category_id: food }, { category_id: daily, amount: 1001 } ]),
                      "費目の金額の合計が、金額を超えています"
    assert with_items(1000, [ { category_id: food }, { category_id: daily, amount: 1000 } ]).valid?
  end

  test "返金（マイナス）では、2つ目以降の合計がマイナスに超えていれば止める" do
    assert_item_error with_items(-1000, [ { category_id: food }, { category_id: daily, amount: -1001 } ]),
                      "費目の金額の合計が、金額を超えています"
    assert with_items(-1000, [ { category_id: food }, { category_id: daily, amount: -400 } ]).valid?
  end

  test "費目の金額が整数でなければ止める" do
    assert_item_error with_items(1000, [ { category_id: food }, { category_id: daily, amount: "abc" } ]),
                      "費目の金額は整数で入力してください"
  end

  test "支出の収支には支出の費目、収入の収支には収入の費目だけ" do
    assert_item_error with_items(1000, [ { category_id: categories(:salary).id } ]), "支出の費目を選んでください"
    assert_item_error with_items(1000, [ { category_id: food } ], kind: "income"), "収入の費目を選んでください"
  end

  # ---- 消した（非表示の）ものの扱い ----

  test "消した費目・口座・カードは、新しくは選べない" do
    categories(:daily).update!(is_active: false)
    accounts(:wife_living).update!(is_active: false)

    transaction = with_items(1000, [ { category_id: food }, { category_id: daily } ])
    assert_item_error transaction, "消した費目は選べません"
    assert_includes transaction.errors.full_messages, "口座は、消したものを選べません"

    cards(:husband_rakuten).update!(is_active: false)
    with_card = build_transaction(account: nil, card: cards(:husband_rakuten))
    assert_not with_card.valid?
    assert_includes with_card.errors.full_messages, "カードは、消したものを選べません"
  end

  test "すでに付いている消した費目・口座は、直すときもそのまま残せる" do
    transaction = transactions(:october_salary)
    categories(:salary).update!(is_active: false)
    accounts(:husband_salary).update!(is_active: false)

    transaction.assign_items([ { category_id: categories(:salary).id } ])
    transaction.memo = "賞与込み"

    assert transaction.valid?
  end

  test "費目を付け直すと、同じ費目の行は使い回し、外した費目は消える" do
    transaction = transactions(:supermarket)
    food_item = transaction_items(:supermarket_food)

    transaction.assign_items([ { category_id: daily }, { category_id: food, amount: 500 } ])
    transaction.save!

    assert_equal [ daily, food ], transaction.reload.items.map(&:category_id)
    assert_equal food_item.id, transaction.items.second.id
    assert_equal [ 4500, 500 ], transaction.computed_item_amounts

    transaction.assign_items([ { category_id: food } ])
    transaction.save!
    assert_equal [ food ], transaction.reload.items.map(&:category_id)
  end

  # ---- CSV から取り込んだ収支（D-6 3-6） ----

  test "CSV の収支は、日付・金額・支出先・カードを直せない" do
    transaction = transactions(:supermarket)
    transaction.assign_attributes(date: Date.new(2026, 10, 11), amount: 6000, payee: "△△スーパー",
                                  card: nil, account: accounts(:husband_salary))

    assert_not transaction.valid?
    assert_equal [ "日付は、CSV から取り込んだ収支では直せません",
                   "金額は、CSV から取り込んだ収支では直せません",
                   "支出先・入金元は、CSV から取り込んだ収支では直せません",
                   "カードは、CSV から取り込んだ収支では直せません" ],
                 transaction.errors.full_messages.select { |m| m.include?("CSV") }
  end

  test "CSV の収支でも、費目とメモは直せる" do
    transaction = transactions(:supermarket)
    transaction.assign_items([ { category_id: daily } ])
    transaction.memo = "まとめ買い"

    assert transaction.valid?
  end

  test "名義と支払いの呼び名は、口座・カードから決まる" do
    assert_equal members(:husband).id, transactions(:supermarket).member_id
    assert_equal "夫の楽天カード", transactions(:supermarket).payment_label
    assert_equal "〇〇銀行 給与口座", transactions(:october_salary).payment_label
  end
end
