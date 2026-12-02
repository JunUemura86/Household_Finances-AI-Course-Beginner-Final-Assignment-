# T-15 insurance_pdfs（保険の書類）D-5 2-2・4-1
# ファイル名・大きさ・保存場所は Active Storage のテーブルに記録されるので、ここには持たない
class CreateInsurancePdfs < ActiveRecord::Migration[8.1]
  def change
    create_table :insurance_pdfs do |t|
      t.references :insurance, null: false, foreign_key: true

      t.timestamps
    end
  end
end
