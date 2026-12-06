# このアプリ専用の小さな手順
require "io/console"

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
end
