require "test_helper"

# T-11 収支の費目の入力チェック（D-8 ②）
class TransactionItemTest < ActiveSupport::TestCase
  test "同じ収支に同じ費目は1つだけ" do
    item = TransactionItem.new(parent_transaction: transactions(:supermarket), category: categories(:food), sort_order: 3)

    assert_not item.valid?
    assert_includes item.errors.full_messages, "費目はすでに登録されています"
  end

  test "金額は空でもよい（空なら均等に分ける）" do
    item = TransactionItem.new(parent_transaction: transactions(:supermarket), category: categories(:utility), sort_order: 3)

    assert item.valid?
  end
end
