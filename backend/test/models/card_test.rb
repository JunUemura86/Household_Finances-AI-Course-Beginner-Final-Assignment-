require "test_helper"

# T-03 カードの入力チェック（D-8 ②）
class CardTest < ActiveSupport::TestCase
  def build_card(**attrs)
    Card.new({ member: members(:husband), company: "rakuten", label: "夫の楽天カード",
               debit_account: accounts(:husband_salary) }.merge(attrs))
  end

  test "テスト用のデータは正しい" do
    assert cards(:husband_rakuten).valid?
  end

  test "カード会社は決まったコード（rakuten）なら入れられる" do
    assert build_card.valid?
  end

  test "決まっていないカード会社のコードは、入力の間違いとして止める（D-5 2-1）" do
    card = build_card(company: "no_such_company")

    assert_not card.valid?
    assert_includes card.errors.full_messages, "カード会社の選び方が正しくありません"
  end

  test "引き落とし口座を選んでいなければ止める" do
    card = build_card(debit_account: nil)

    assert_not card.valid?
    assert_includes card.errors.full_messages, "引き落とし口座を選んでください"
  end

  test "呼び名が空なら止める" do
    card = build_card(label: "")

    assert_not card.valid?
    assert_includes card.errors.full_messages, "呼び名を入力してください"
  end
end
