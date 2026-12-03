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
end
