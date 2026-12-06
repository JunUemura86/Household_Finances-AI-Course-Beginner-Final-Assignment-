# このアプリ専用の小さな手順
require "io/console"
require "open3"

namespace :app do
  # 家族共通のパスワードから、.env に書く APP_PASSWORD_HASH の1行を作る（NF-16、D-7 3-2）
  # 使い方：docker compose exec app bin/rails app:password_hash
  # パスワードそのものは、どこにも保存しない。画面にも出さない
  desc "家族共通のパスワードから、.env に書く APP_PASSWORD_HASH の1行を作る"
  task password_hash: :environment do
    # 打った文字を画面に出さずに読む。画面がない（パイプで渡された）ときは、そのまま1行読む
    read_password = lambda do |prompt|
      if $stdin.tty?
        $stdin.getpass(prompt).to_s
      else
        print prompt
        $stdin.gets.to_s.chomp
      end
    end

    password = read_password.call("パスワードを入力してください（画面には表示されません）：")
    abort "パスワードが空です。もう一度やり直してください" if password.empty?

    confirmation = read_password.call("確認のため、もう一度入力してください：")
    abort "1回目と2回目が違います。もう一度やり直してください" unless password == confirmation

    # bcrypt のハッシュには「$」が入る。Docker が .env の「$」を別の値に読み替えないよう、'…' で囲む
    puts
    puts "次の1行を、リポジトリの一番上にある .env に書いてください（すでにあれば置き換える）："
    puts
    puts "APP_PASSWORD_HASH='#{AppPassword.create_hash(password)}'"
    puts
    puts "書いたら docker compose up -d で Rails を起動し直すと、新しいパスワードが使えます"
  end

  # お知らせメールの設定（.env の MAIL_ENABLED・GMAIL_ADDRESS・GMAIL_APP_PASSWORD・NOTIFY_TO）を確かめるため、
  # 送り先にテストのメールを1通送る
  # 使い方：docker compose exec app bin/rails app:test_mail
  desc "お知らせメールの送り先に、設定の確認のメールを1通送る"
  task test_mail: :environment do
    abort ".env の MAIL_ENABLED が true ではありません。README の手順で設定してください" unless ENV["MAIL_ENABLED"] == "true"

    recipients = ENV["NOTIFY_TO"].to_s.split(",").map(&:strip).reject(&:empty?)
    abort ".env の NOTIFY_TO（送り先）が空です" if recipients.empty?

    SystemMailer.test_mail(to: recipients).deliver_now
    puts "#{recipients.size}件の送り先に、テストのメールを送りました。届いているか確かめてください"
  rescue Net::SMTPAuthenticationError
    abort "Gmail にログインできませんでした。GMAIL_ADDRESS と GMAIL_APP_PASSWORD（アプリパスワード）を確かめてください"
  end

  # 今すぐバックアップを取る（毎日のバックアップとは別。30日で消える対象にはしない）
  # 使い方：docker compose exec app bin/rails app:backup_now
  desc "今すぐバックアップを取る（manual_日時 のフォルダ）"
  task backup_now: :environment do
    folder = BackupRunner.snapshot
    puts "バックアップを取りました：#{File.basename(folder)}（.env の BACKUP_DIR のフォルダの中）"
  end

  # バックアップのフォルダから、データベースと保険の PDF を元に戻す（MC-15）
  # 使い方：docker compose exec app bin/rails "app:restore[backup_2026-12-06]"
  # 今のデータは、バックアップの時点の内容で置き換わる（元に戻せない）ので、yes と打たないと戻さない
  desc "バックアップのフォルダから、データベースと保険の PDF を元に戻す"
  task :restore, [ :folder ] => :environment do |_task, args|
    abort "戻すフォルダの名前を書いてください。例：bin/rails \"app:restore[backup_2026-12-06]\"" if args[:folder].blank?

    folder = File.join(ENV.fetch("BACKUP_TARGET", "/backup"), File.basename(args[:folder]))
    sql = File.join(folder, "database.sql")
    abort "#{File.basename(folder)} に database.sql がありません" unless File.exist?(sql)

    puts "#{File.basename(folder)} の時点の内容に戻します。今のデータは置き換わり、元に戻せません。"
    print "よければ yes と打ってください："
    answer = ENV["CONFIRM"] == "yes" ? "yes" : $stdin.gets.to_s.strip
    abort "やめました" unless answer == "yes"

    db = ActiveRecord::Base.connection_db_config.configuration_hash
    command = [ "mysql", "-h", db[:host].to_s, "-u", db[:username].to_s, "--skip-ssl-verify-server-cert", db[:database].to_s ]
    _, error, status = Open3.capture3({ "MYSQL_PWD" => db[:password].to_s }, *command, stdin_data: File.read(sql))
    abort "データベースを戻せませんでした：#{error.strip}" unless status.success?

    storage_backup = File.join(folder, "storage")
    storage = ActiveStorage::Blob.service.try(:root)
    if storage && Dir.exist?(storage_backup)
      FileUtils.rm_rf(Dir.children(storage).map { |name| File.join(storage, name) })
      FileUtils.cp_r(Dir.children(storage_backup).map { |name| File.join(storage_backup, name) }, storage)
    end
    puts "戻しました。画面を再読み込みしてください"
  end

  # 速さの確認（MC-16、NF-04〜06）のための、10年分の作り物のデータ（収支 約3万件）を入れる
  # 本物のデータと混ざるので、先に bin/rails app:backup_now でバックアップを取り、終わったら app:restore で戻す
  # 使い方：docker compose exec -e FAKE_DATA_OK=yes app bin/rails app:fake_data
  # 毎時の処理がメールを送ったり固定費を記録したりしないよう、保険と固定費は入れない
  desc "速さの確認のための、10年分の作り物のデータを入れる（FAKE_DATA_OK=yes が必要）"
  task fake_data: :environment do
    abort "本物のデータと混ざります。先にバックアップを取り、FAKE_DATA_OK=yes を付けて動かしてください" unless ENV["FAKE_DATA_OK"] == "yes"

    FakeData.new.insert
  end

  # 見せるための作り物のデータ（README の画面イメージ・操作動画、AWS に載せるときのダミーデータ）を入れる
  # 本物のデータと混ざらないよう、口座・収支・保険・ローンが1件もない（最初のデータだけの）ときだけ入れる
  # 使い方：docker compose exec -e DEMO_DATA_OK=yes app bin/rails app:demo_data
  desc "見せるための作り物のデータを入れる（DEMO_DATA_OK=yes が必要。データが空のときだけ）"
  task demo_data: :environment do
    abort "作り物のデータを入れます。DEMO_DATA_OK=yes を付けて動かしてください" unless ENV["DEMO_DATA_OK"] == "yes"
    if [ Account, Transaction, Insurance, Loan ].any?(&:exists?)
      abort "口座・収支・保険・ローンのどれかがすでにあります。本物のデータと混ざらないよう、空のときだけ入れます"
    end

    DemoData.new.insert
  end
end
