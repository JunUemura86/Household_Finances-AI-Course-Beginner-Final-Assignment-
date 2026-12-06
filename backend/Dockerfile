# Rails を動かす箱の作り方（D-1, D-2）
# 自宅の PC で動かすための作り。AWS 用の作りは D-9 の段階で考える

# Ruby の番号は backend/.ruby-version と合わせる（D-7 3-1）
FROM ruby:4.0.10-slim

# Rails と MySQL につなぐ道具（mysql2）を入れるのに必要な部品と、
# 毎朝のバックアップでデータベースを書き出す道具（default-mysql-client の mysqldump：D-6 2-3）
RUN apt-get update -qq \
  && apt-get install -y --no-install-recommends \
    build-essential git pkg-config libyaml-dev default-libmysqlclient-dev default-mysql-client \
  && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# 先に道具の一覧だけを入れて道具を入れる（一覧が変わらなければ、次から入れ直さずに済む）
COPY Gemfile Gemfile.lock ./
RUN bundle install

COPY . .

EXPOSE 3000

# 前回の停止で残ったファイルを消し、テーブルを最新にしてから起動する
CMD ["bash", "-c", "rm -f tmp/pids/server.pid && bin/rails db:prepare && bin/rails server -b 0.0.0.0 -p 3000"]
