require "test_helper"

# T-01 名義の入力チェック（D-8 ②）
class MemberTest < ActiveSupport::TestCase
  test "テスト用のデータは正しい" do
    assert members(:husband).valid?
  end

  test "表示名が空なら、日本語のメッセージで止める" do
    member = Member.new(name: "", sort_order: 1)

    assert_not member.valid?
    assert_includes member.errors.full_messages, "表示名を入力してください"
  end

  test "表示名は255文字まで" do
    assert Member.new(name: "あ" * 255, sort_order: 1).valid?
    assert_not Member.new(name: "あ" * 256, sort_order: 1).valid?
  end

  test "並び順は整数" do
    member = Member.new(name: "夫", sort_order: 1.5)

    assert_not member.valid?
    assert_includes member.errors.full_messages, "並び順は整数で入力してください"
  end

  test "口座を持っている名義は、データベースが消させない（D-5 1-3）" do
    assert_raises(ActiveRecord::InvalidForeignKey) { members(:husband).destroy }
  end
end
