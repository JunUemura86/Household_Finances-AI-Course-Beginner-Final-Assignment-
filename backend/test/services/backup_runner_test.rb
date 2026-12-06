require "test_helper"

# バックアップ（BackupRunner）のテスト（D-8 2-3、D-6 2-3）
# バックアップ先は、テストのたびに作る一時的なフォルダ。データベースはテスト用のもの
class BackupRunnerTest < ActiveSupport::TestCase
  TODAY = Date.new(2026, 12, 6)

  setup { @target = Dir.mktmpdir("backup-test") }
  teardown { FileUtils.rm_rf(@target) }

  def run_backup(today: TODAY, target: @target, enabled: true) = BackupRunner.run(today:, target:, enabled:)

  def folder(date) = File.join(@target, "backup_#{date.iso8601}")

  test "日付のフォルダに、データベースの書き出しと PDF のフォルダを作る" do
    assert_equal :created, run_backup

    sql = File.read(File.join(folder(TODAY), "database.sql"))
    assert_includes sql, "CREATE TABLE `transactions`"
    assert_includes sql, "INSERT INTO `transactions`"
    assert Dir.exist?(File.join(folder(TODAY), "storage"))
    assert_not Dir.exist?("#{folder(TODAY)}.partial")
  end

  test "今日の分があれば作らない" do
    run_backup
    File.write(File.join(folder(TODAY), "印"), "")

    assert_equal :exists, run_backup
    assert File.exist?(File.join(folder(TODAY), "印"))
  end

  test "30日より古いものは消え、30日分は残る。日付の名前でないフォルダは消さない" do
    [ TODAY - 29, TODAY - 30, TODAY - 45 ].each { |date| FileUtils.mkdir_p(folder(date)) }
    FileUtils.mkdir_p(File.join(@target, "大事なメモ"))

    run_backup

    assert Dir.exist?(folder(TODAY - 29))
    assert_not Dir.exist?(folder(TODAY - 30))
    assert_not Dir.exist?(folder(TODAY - 45))
    assert Dir.exist?(File.join(@target, "大事なメモ"))
  end

  test "バックアップ先がなければ何もしない" do
    missing = File.join(@target, "外したハードディスク")

    assert_equal :unavailable, run_backup(target: missing)
    assert_not Dir.exist?(missing)
  end

  test "バックアップ先が設定されていなければ何もしない" do
    assert_equal :disabled, run_backup(enabled: false)
    assert_empty Dir.children(@target)
  end

  test "途中で失敗したら、半端なフォルダを残さない（次の時間にもう一度試せる）" do
    # 書き出しが必ず失敗する部品で試す（元の BackupRunner には手を触れない）
    failing = Class.new(BackupRunner) do
      private

      def dump_database(_path) = raise("書き出しに失敗")
    end
    assert_equal :failed, failing.new(today: TODAY, target: @target, enabled: true).run

    assert_empty Dir.children(@target)
    assert_equal :created, run_backup
  end

  test "今すぐのバックアップは manual_日時 のフォルダにでき、30日で消える対象にならない" do
    folder = BackupRunner.snapshot(target: @target, now: Time.zone.parse("2026-10-01 15:20:49"))

    assert_equal "manual_2026-10-01_152049", File.basename(folder)
    assert File.exist?(File.join(folder, "database.sql"))

    run_backup
    assert Dir.exist?(folder)
  end

  test "今すぐのバックアップは、バックアップ先がなければ止める" do
    assert_raises(RuntimeError) { BackupRunner.snapshot(target: File.join(@target, "ない場所")) }
  end
end
