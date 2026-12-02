# T-16 notification_logs（通知の送信履歴）D-5 4-1
class CreateNotificationLogs < ActiveRecord::Migration[8.1]
  def change
    create_table :notification_logs do |t|
      t.references :insurance, null: false, foreign_key: true
      t.string :notify_type, limit: 20, null: false
      t.date :target_date, null: false
      t.integer :days_before, null: false
      t.datetime :sent_at, null: false
      t.string :result, limit: 20, null: false

      t.timestamps
    end
  end
end
