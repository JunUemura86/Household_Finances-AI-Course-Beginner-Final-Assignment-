require "test_helper"

# T-06 振り分けルールの入力チェック（D-8 ②）
class CategoryRuleTest < ActiveSupport::TestCase
  test "同じキーワードは1つだけ" do
    rule = CategoryRule.new(keyword: "〇〇スーパー", category: categories(:daily))

    assert_not rule.valid?
    assert_includes rule.errors.full_messages, "キーワードはすでに登録されています"
  end

  test "キーワードが空なら止める" do
    rule = CategoryRule.new(keyword: "", category: categories(:food))

    assert_not rule.valid?
    assert_includes rule.errors.full_messages, "キーワードを入力してください"
  end
end
