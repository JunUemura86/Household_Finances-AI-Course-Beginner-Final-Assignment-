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
end
