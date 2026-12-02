# T-10 recurrings（固定費）に、保険・ローンとのつながりを足す（D-5 3-2）
# 保険・ローンのテーブルができてから足すため、固定費のテーブルとは別の手順にした
class AddInsuranceAndLoanToRecurrings < ActiveRecord::Migration[8.1]
  def change
    # 1つの保険・1つのローンに、固定費は1つだけ
    add_reference :recurrings, :insurance, foreign_key: true, index: { unique: true }
    add_reference :recurrings, :loan, foreign_key: true, index: { unique: true }
  end
end
