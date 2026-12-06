require "test_helper"

# 見せるための作り物のデータ（README・AWS 用）が、最初のデータだけの空のデータベースにエラーなく入ること
class DemoDataTest < ActiveSupport::TestCase
  setup do
    # テスト用の作り物（fixtures）を全部消し、最初のデータ（db/seeds.rb）だけの状態にする
    connection = ActiveRecord::Base.connection
    connection.disable_referential_integrity do
      (connection.tables - %w[schema_migrations ar_internal_metadata]).each do |table|
        connection.execute("DELETE FROM #{connection.quote_table_name(table)}")
      end
    end
    load Rails.root.join("db/seeds.rb")
  end

  test "口座・カード・収支・保険・ローン・固定費が入り、固定費とローンの返済も記録される" do
    travel_to Date.new(2026, 12, 6) do
      assert_output(/作り物のデータを入れました/) { DemoData.new.insert }

      assert_equal 3, Account.count
      assert_equal 2, Card.count
      assert_equal 36, Balance.count
      assert_equal 3, Insurance.count
      assert_equal 3, Loan.count
      # 口座からの固定費3つ＋口座払いの保険2つ（医療・自動車）＋ローン3つ
      assert_equal 8, Recurring.count
      assert Transaction.source_recurring.exists?(recurring: Loan.find_by!(label: "マイカーローン").recurring)
      assert Transaction.source_csv.exists?
      assert Transaction.joins(:transaction_items).group(:id).having("COUNT(*) = 2").exists?, "費目が2つの収支がない"
      # 今月の給与が、今日の日付で入っている（ホームの収入が0円にならないように）
      assert_equal 2, Transaction.income.where(date: Date.new(2026, 12, 1)..Date.new(2026, 12, 6)).count
    end
  end
end
