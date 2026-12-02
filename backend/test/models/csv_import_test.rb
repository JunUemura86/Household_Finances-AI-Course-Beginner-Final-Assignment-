require "test_helper"

# T-08 取り込み履歴の入力チェック（D-8 ②）
class CsvImportTest < ActiveSupport::TestCase
  test "テスト用のデータは正しい" do
    assert csv_imports(:october).valid?
  end

  test "件数はマイナスにできない" do
    csv_import = csv_imports(:october)
    csv_import.skipped_count = -1

    assert_not csv_import.valid?
    assert_includes csv_import.errors.full_messages, "重複で飛ばした件数は0以上にしてください"
  end
end
