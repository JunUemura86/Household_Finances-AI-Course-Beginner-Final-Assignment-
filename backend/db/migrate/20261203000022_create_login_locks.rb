# T-21 login_locks（ログインのロック）D-5 2-3・4-3
# 1行だけのテーブル。パスワードは家族で1つなので、ロックも家族全体で1つ
class CreateLoginLocks < ActiveRecord::Migration[8.1]
  def change
    create_table :login_locks do |t|
      t.integer :failed_count, null: false, default: 0
      t.datetime :locked_until

      t.timestamps
    end
  end
end
