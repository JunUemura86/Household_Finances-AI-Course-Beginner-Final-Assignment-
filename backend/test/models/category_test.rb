require "test_helper"

# T-05 費目の入力チェック（D-8 ②）
class CategoryTest < ActiveSupport::TestCase
  test "テスト用のデータは正しい" do
    assert categories(:food).valid?
  end

  test "収入か支出かは、決まったコード（income・expense）だけ" do
    category = Category.new(name: "食費", kind: "no_such_kind", sort_order: 1)

    assert_not category.valid?
    assert_includes category.errors.full_messages, "収入か支出かの選び方が正しくありません"
  end

  test "費目名が空なら止める" do
    category = Category.new(name: "", kind: "expense", sort_order: 1)

    assert_not category.valid?
    assert_includes category.errors.full_messages, "費目名を入力してください"
  end
end
