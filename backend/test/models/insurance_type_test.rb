require "test_helper"

# T-12 保険の種類の入力チェック（D-8 ②）
class InsuranceTypeTest < ActiveSupport::TestCase
  test "種類名が空なら止める" do
    insurance_type = InsuranceType.new(name: "", sort_order: 1)

    assert_not insurance_type.valid?
    assert_includes insurance_type.errors.full_messages, "種類名を入力してください"
  end
end
