require "open3"

# バックアップ（NF-21、D-6 2-3）
#
# データベースの中身全部と PDF のフォルダを、バックアップ先（箱の中の /backup。Mac 側の場所は .env の BACKUP_DIR）に、
# 日付の名前のフォルダ（例：backup_2026-11-30）でコピーする。何度動かしても結果は同じ（D-6 1-2）
# - 今日のフォルダがあれば、何もしない
# - 30日分を残し、それより古いフォルダは消す
# - バックアップ先が設定されていない・見えないときは、何もせずに終わる（次の時間にもう一度試す）
# - 途中で止まっても半端なフォルダを「今日の分」と見なさないよう、作っている途中は .partial の名前にしておく
class BackupRunner
  KEEP_DAYS = 30
  FOLDER_PATTERN = /\Abackup_(\d{4}-\d{2}-\d{2})\z/

  # 結果（:created・:exists・:disabled・:unavailable・:failed）を返す
  def self.run(today: Date.current, target: ENV.fetch("BACKUP_TARGET", "/backup"),
               enabled: ENV["BACKUP_ENABLED"] == "true")
    new(today:, target:, enabled:).run
  end

  # 毎日のバックアップとは別に、今すぐバックアップを取る（bin/rails app:backup_now）
  # フォルダの名前は manual_（日時）。日付の名前ではないので、30日で消える対象にならない。作ったフォルダの場所を返す
  def self.snapshot(target: ENV.fetch("BACKUP_TARGET", "/backup"), now: Time.current)
    raise "バックアップ先（#{target}）が見えません" unless Dir.exist?(target) && File.writable?(target)

    runner = new(today: now.to_date, target:, enabled: true)
    folder = File.join(target, "manual_#{now.strftime('%Y-%m-%d_%H%M%S')}")
    raise "バックアップに失敗しました。ログを確かめてください" unless runner.send(:create, folder) == :created

    folder
  end

  def initialize(today:, target:, enabled:)
    @today = today
    @target = target
    @enabled = enabled
  end

  def run
    unless @enabled
      Rails.logger.info("[バックアップ] .env に BACKUP_DIR が書かれていないので、バックアップしません")
      return :disabled
    end
    unless Dir.exist?(@target) && File.writable?(@target)
      Rails.logger.warn("[バックアップ] バックアップ先が見えないので、次の時間にもう一度試します")
      return :unavailable
    end

    result = Dir.exist?(folder) ? :exists : create(folder)
    remove_old_folders
    result
  end

  private

  def folder = File.join(@target, "backup_#{@today.iso8601}")

  def create(folder)
    partial = "#{folder}.partial"
    FileUtils.rm_rf(partial)
    FileUtils.mkdir_p(partial)
    dump_database(File.join(partial, "database.sql"))
    copy_pdfs(File.join(partial, "storage"))
    File.rename(partial, folder)
    Rails.logger.info("[バックアップ] #{File.basename(folder)} を作りました")
    :created
  rescue StandardError => e
    FileUtils.rm_rf(partial)
    Rails.logger.error("[バックアップ] 失敗しました（次の時間にもう一度試します）：#{e.class} #{e.message}")
    :failed
  end

  # データベースの中身全部を、SQL のファイルに書き出す（mysqldump）
  # パスワードは画面やログに出ないよう、環境変数（MYSQL_PWD）で渡す
  # 箱どうしの通信は Mac の外に出ないので、暗号化はしたまま、MySQL が自分で作った証明書の確かめだけを省く
  def dump_database(path)
    db = ActiveRecord::Base.connection_db_config.configuration_hash
    command = [ "mysqldump", "-h", db[:host].to_s, "-u", db[:username].to_s, "--skip-ssl-verify-server-cert",
                "--single-transaction", "--no-tablespaces", "--result-file=#{path}", db[:database].to_s ]
    _, error, status = Open3.capture3({ "MYSQL_PWD" => db[:password].to_s }, *command)
    raise "データベースを書き出せませんでした：#{error.strip}" unless status.success?
  end

  # 保険の PDF（Active Storage が保存しているフォルダ）を、まるごとコピーする
  def copy_pdfs(path)
    source = ActiveStorage::Blob.service.try(:root)
    if source && Dir.exist?(source)
      FileUtils.cp_r(source, path)
    else
      FileUtils.mkdir_p(path)
    end
  end

  # 30日分を残し、それより古い日付のフォルダを消す（日付の名前のフォルダだけを見る）
  def remove_old_folders
    oldest_kept = @today - (KEEP_DAYS - 1)
    Dir.children(@target).each do |name|
      date = name[FOLDER_PATTERN, 1]
      FileUtils.rm_rf(File.join(@target, name)) if date && Date.iso8601(date) < oldest_kept
    end
  end
end
