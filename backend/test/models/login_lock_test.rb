require "test_helper"

# T-21 ログインのロックの入力チェック（D-8 ②）
class LoginLockTest < ActiveSupport::TestCase
  test "何も入れなければ、間違えた回数は0・ロックなしで作られる" do
    lock = LoginLock.new

    assert_equal 0, lock.failed_count
    assert_nil lock.locked_until
  end

  test "間違えた回数はマイナスにできない" do
    lock = login_locks(:only)
    lock.failed_count = -1

    assert_not lock.valid?
  end
end
