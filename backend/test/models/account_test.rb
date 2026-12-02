require "test_helper"

# T-02 口座の入力チェック（D-8 ②）
class AccountTest < ActiveSupport::TestCase
  def build_account(**attrs)
    Account.new({ member: members(:husband), bank_name: "〇〇銀行", label: "給与口座", sort_order: 1 }.merge(attrs))
  end

  test "テスト用のデータは正しい" do
    assert accounts(:husband_salary).valid?
  end

  test "何も入れなければ、使用中（is_active が true）で作られる" do
    assert build_account.is_active
  end

  test "名義を選んでいなければ止める" do
    account = build_account(member: nil)

    assert_not account.valid?
    assert_includes account.errors.full_messages, "名義を選んでください"
  end

  test "銀行名・呼び名が空なら止める" do
    account = build_account(bank_name: "", label: "")

    assert_not account.valid?
    assert_includes account.errors.full_messages, "銀行名を入力してください"
    assert_includes account.errors.full_messages, "呼び名を入力してください"
  end

  test "呼び名は255文字まで" do
    account = build_account(label: "あ" * 256)

    assert_not account.valid?
    assert_includes account.errors.full_messages, "呼び名は255文字以内で入力してください"
  end

  test "使われている口座（残高・カード・収支・固定費）は、データベースが消させない（D-5 1-3）" do
    assert_raises(ActiveRecord::InvalidForeignKey) { accounts(:husband_salary).destroy }
  end
end
