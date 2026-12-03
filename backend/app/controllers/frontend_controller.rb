# 画面の入り口（index.html）を返す窓口（D-7 1-4）
# 画面の途中の住所（例：/loans/3）を直接開いたり再読み込みしたりしても、
# 画面が表示されるようにするため。どの画面を出すかは、画面側（Vue Router）が決める
class FrontendController < ApplicationController
  # 画面の入り口は、ログインしていなくても返す（ログイン画面を出すため）
  skip_before_action :require_login

  def index
    index_file = Rails.public_path.join("index.html")

    if index_file.exist?
      send_file index_file, type: "text/html", disposition: "inline"
    else
      render plain: "画面のファイルがまだありません。frontend/ で npm run build を実行してください。",
             status: :service_unavailable
    end
  end
end
