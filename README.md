# 家計簿 SPA（家計・保険・ローンの管理）

夫婦の家計簿・加入中の保険・ローンの状況を、1つのアプリでまとめて確認できるシングルページアプリケーション（SPA）です。  
スクールの AI エンジニアコース初級編の最終課題として作っています。

- **利用者**：夫婦2人。PC とスマホのブラウザで使う
- **使う場所**：ふだんは自宅の PC で動かし、家の Wi-Fi の中から使う。課題の確認のときだけ AWS に載せる
- **今の状態**：完成して、自宅で使っています。課題の確認用に、AWS（EC2 ＋ RDS）へ HTTPS で載せられることも確かめました（[AWS に載せる](#aws-に載せる課題の確認のときだけ)）

## 操作動画

ログインから、収支の記録・CSV の取り込み・レポート・保険・ローンまでの基本の操作です（約1分20秒）。

https://github.com/user-attachments/assets/22e75c4d-0569-446e-9e2c-82efa639d45a

## 画面イメージ

画面に出ている銀行・保険会社・お店の名前と金額は、すべて作り物のデータです（[作り物のデータを入れる](#作り物のデータを入れる)）。

| ホーム（PC） | 収支一覧（PC） |
|---|---|
| ![ホームの画面（PC）](docs/images/home-pc.png) | ![収支一覧の画面（PC）](docs/images/transactions-pc.png) |

| レポート（PC） | 保険の詳細（PC） |
|---|---|
| ![レポートの画面（PC）](docs/images/report-pc.png) | ![保険の詳細の画面（PC）](docs/images/insurance-detail-pc.png) |

| ローンの詳細（PC） | ホーム・収支一覧（スマホ） |
|---|---|
| ![ローンの詳細の画面（PC）](docs/images/loan-detail-pc.png) | ![ホームの画面（スマホ）](docs/images/home-phone.png) ![収支一覧の画面（スマホ）](docs/images/transactions-phone.png) |

## 主な機能

**家計簿**

- 楽天カードの CSV を読み込んで、支出をまとめて記録する。お店の名前から費目（食費・日用品など）を自動で振り分ける
- 口座から引き落とされる固定費（ローン・保険・水道代など）を、支払い日に自動で記録する
- 1件の支出に費目を複数付けられる（例：スーパーで食費と日用品を買ったとき）
- 月ごとの収支を「夫婦合計／夫／妻」で切り替えて見る。12か月の推移、費目ごとの支出、支出先ランキング
- 費目ごとに予算を決めて、使いすぎを確かめる

**資産**

- 各口座の月末残高を入力すると、資産の合計と月ごとの変化をグラフで表示する

**保険**

- 加入目的・保障内容・保険料・更新日などを一覧で確認する。保険証券などの PDF を保存する
- 更新日・満期日が近づくと、アプリの中で目立たせ、30日前と7日前にメールで知らせる

**ローン**

- 住宅ローン（ペアローン）とマイカーローンの返済予定表を自動で計算する。変動金利・5年ルール・125%ルール・ボーナス返済に対応する
- 実際の繰上返済を記録し、繰上返済をした場合の効果（期間短縮型・返済額軽減型）を試算する

**全体**

- ローン・保険の専門用語の横の **ⓘ ボタン**で、初心者向けの説明を表示する。分からなければ「Claude に聞く」で質問できる
- 家族共通のパスワードでログインする

## 使っている技術

| 分類 | 技術 | バージョン | 選んだ理由 |
|---|---|---|---|
| 画面 | Vue 3 ＋ TypeScript | Vue 3.5 系、TypeScript 6.0 系 | 画面を部品に分けて作れる。TypeScript で書き間違いを早く見つけられる |
| 画面の部品 | Naive UI | 2 系 | Vue 3 と TypeScript で作られていて、Vite・React・Tailwind を使っていない。入力欄・カレンダー・確認画面などがそろっている |
| 画面のファイルをまとめる道具 | webpack | 5 系 | 課題の決まりで Vite が使えないため |
| 画面の道具を動かすもの | Node.js | 26 系 | webpack・TypeScript などを動かすため |
| サーバー | Ruby ＋ Ruby on Rails（API モード） | Ruby 4.0 系、Rails 8.1 系 | 登録・一覧・修正・削除を少ないコードで作れる。メール・ファイル保存・定時処理の仕組みがそろっている |
| データベース | MySQL | 8.4 系 | AWS の RDS で使える（課題の決まりで PostgreSQL は使えない） |
| 動かし方 | Docker（Docker Compose） | － | 自宅の PC と AWS で同じように動かせる |
| AWS の作り方 | Terraform | － | EC2・RDS をファイルに書いた内容で作り、まとめて消せる |

このほか、グラフに Chart.js、画面の切り替えに Vue Router、書き方のチェックに ESLint・Prettier・RuboCop、テストに Minitest・Jest を使います。詳しくは [D-1 技術選定](docs/design/D1_tech_stack.md) を見てください。

## 全体の構成

**自宅の PC で動かすとき**（ふだんの使い方）

```mermaid
flowchart TB
    PHONE["ブラウザ（スマホ・PC）"]
    APP["Rails（Docker）"]
    DB[("MySQL 8.4（Docker）")]
    GMAIL["Gmail"]
    PHONE -->|家の Wi-Fi| APP
    APP --> DB
    APP -->|お知らせメール| GMAIL
```

- Rails が、画面のファイル（Vue で作ったもの）を届け、API でデータを返す。毎朝の処理（固定費の記録・メール通知・バックアップ）も行う
- インターネットには公開しない

**AWS に載せるとき**（課題の確認のときだけ）

```mermaid
flowchart TB
    USER["ブラウザ"]
    NGINX["nginx（EC2）"]
    RAILS["Rails（EC2）"]
    RDS[("RDS：MySQL 8.4")]
    USER -->|HTTPS| NGINX
    NGINX --> RAILS
    RAILS --> RDS
```

- EC2 と RDS だけで作る。HTTPS の証明書は、nginx と certbot で Let's Encrypt から無料で取る
- 本物の家計のデータは入れず、ダミーのデータだけを使う。確認が終わったら消す

詳しくは [D-2 システム構成](docs/design/D2_architecture.md) と [D-9 AWS デプロイ設計](docs/design/D9_aws.md) を見てください。

## 動かし方

### 必要なもの

- Docker（Docker Compose）。Ruby・MySQL は Docker の中で動くので、PC に入れる必要はありません
- Node.js 26 系（画面のファイルを作るため。使うバージョンは [`.node-version`](.node-version) に書いてあります）

### サーバーを含めて動かす

```bash
# 1. 秘密の値のファイルを作り、DB_PASSWORD に好きな文字列を書く（最初の1回だけ）
cp .env.example .env

# 2. 画面のファイルを作る（画面を直したときも、これをやり直す）
cd frontend
npm install      # 画面を作る道具を入れる（最初の1回だけ）
npm run build    # backend/public/ に画面のファイルを出す
cd ..

# 3. Rails と MySQL を起動する（-d は裏で動かし続ける指定）
docker compose up -d --build

# 4. ログインのパスワードを決める（最初の1回と、パスワードを変えるとき）
docker compose exec app bin/rails app:password_hash
#    → 表示された APP_PASSWORD_HASH='…' の1行を .env に書き、もう一度起動する
docker compose up -d
```

- PC では http://localhost:3000 を開く
- スマホでは、同じ Wi-Fi から `http://（Mac の名前）.local:3000` を開く
  - Mac の名前は、ターミナルで `scutil --get LocalHostName` と打つと分かります
- 手順 4 で打ったパスワードは、画面に表示されず、どこにも保存されません。`.env` に入るのは、元に戻せない形（ハッシュ）だけです
- パスワードを5回続けて間違えると、5分間ログインできなくなります
- 止めるときは `docker compose stop`。データベースの中身は消えません
- PC を起動すると、Docker と一緒にアプリも自動で起動します（Docker Desktop の「ログイン時に起動」をオンにしておく）
- 画面のファイルは、メニューのまとまり（家計簿・資産・保険・ローン・設定）ごとに分けてあり、初めて開いたときに読み込みます（最初の表示を速くするため）

### 画面だけを動かす（画面を直しているとき）

画面を直したらすぐ表示に反映される、開発用のサーバーです。

```bash
cd frontend
npm run dev
```

- PC では http://localhost:8081、スマホでは `http://（Mac の名前）.local:8081` を開く
  - 開けないときは、Mac やセキュリティソフトのファイアウォールが node の通信を止めていないか確かめてください
- `/api/` で始まる依頼は Rails（3000 番）に取り次ぐので、先に `docker compose up -d` で Rails も起動しておく
- データは Rails（3000 番）と同じものを使い、保存もされる。ふだん使っているデータを触りたくないときは、下の「作り物のデータを入れる」を参考に、別の PC などで試す

### 作り物のデータを入れる

画面の見本やお試し用に、架空の口座・収支（12か月分）・保険・ローンを入れられます。本物のデータと混ざらないよう、口座・収支・保険・ローンが1件もない（最初の状態の）ときだけ入ります。

```bash
docker compose exec -e DEMO_DATA_OK=yes app bin/rails app:demo_data
```

### サーバーのコマンド（Rails の箱の中で動かす）

| コマンド | すること |
|---|---|
| `docker compose exec app bin/rails test` | サーバーのテスト（Minitest） |
| `docker compose exec app bin/rubocop` | 書き方のチェック（RuboCop） |
| `docker compose exec app bin/brakeman` | 危ない書き方がないかのチェック（Brakeman） |
| `docker compose exec app bin/bundler-audit` | 使っている道具に弱点がないかのチェック（bundler-audit） |
| `docker compose logs -f app` | Rails のログを見る |

### 画面のコマンド（`frontend/` の中で使う）

| コマンド | すること |
|---|---|
| `npm run build` | 本番用の画面のファイルを作る（`backend/public/` に出力する） |
| `npm run typecheck` | TypeScript の型のチェック |
| `npm run lint` | 書き間違いのチェック（ESLint） |
| `npm run format` | 書き方を整える（Prettier） |
| `npm test` | 画面の部品のテスト（Jest） |

## 設定ファイル（.env）

パスワードなどの秘密の値は `.env` に書き、**リポジトリには入れません**。名前だけを書いた見本 [`.env.example`](.env.example) をコピーして使います。AWS に載せるときは、別の `.env` を作ります（[AWS に載せる](#aws-に載せる課題の確認のときだけ)）。

| 名前 | 中身 |
|---|---|
| `APP_PASSWORD_HASH` | 家族共通のパスワードを、元に戻せない形にしたもの |
| `SECRET_KEY_BASE` | ログインの Cookie を偽造されないようにするための鍵 |
| `DB_HOST`・`DB_USERNAME`・`DB_PASSWORD` | データベースの場所・ユーザー・パスワード（自宅では `DB_PASSWORD` だけ書く） |
| `APP_DOMAIN` | アプリのアドレス（AWS のときだけ。例：`13-112-45-6.nip.io`） |
| `GMAIL_ADDRESS`・`GMAIL_APP_PASSWORD` | お知らせメールを送る Gmail と、そのアプリパスワード |
| `NOTIFY_TO` | お知らせメールの送り先（カンマで区切る） |
| `BACKUP_DIR` | 毎日のバックアップの置き場所 |
| `APP_HTTPS` | HTTPS で動かすか（AWS のときだけ `true`） |
| `MAIL_ENABLED` | お知らせメールを送るか（AWS のときは `false`） |

詳しくは [D-7 3-2 秘密の値の扱い](docs/design/D7_structure_rules.md) を見てください。

### 毎朝の処理

固定費の自動記録・お知らせメール・バックアップは、アプリが動いていれば **9時〜23時の毎時0分** と **起動したとき** に自動で動きます（9時より前は動きません）。何度動いても二重にはなりません。

### バックアップの設定

`.env` の `BACKUP_DIR` に、バックアップを置く Mac のフォルダを書きます（例：iCloud Drive のフォルダ）。空白が入るので `'…'` で囲みます。書いたあとは `docker compose up -d --force-recreate app` で箱を作り直します。

```
BACKUP_DIR='/Users/（Mac のユーザー名）/Library/Mobile Documents/com~apple~CloudDocs/家計簿バックアップ'
```

日付の名前のフォルダ（例：`backup_2026-12-06`）に、データベースの書き出し（`database.sql`）と保険の PDF（`storage`）が入ります。30日分を残します。

今すぐバックアップを取りたいときは、次のコマンドを使います（`manual_日時` のフォルダができ、30日で消える対象にはなりません）。

```bash
docker compose exec app bin/rails app:backup_now
```

### バックアップから戻す

**今のデータは、バックアップの時点の内容に置き換わり、元に戻せません。** 迷ったら、先に `app:backup_now` で今の状態を残してから戻します。

1. バックアップ先のフォルダの中から、戻したいフォルダの名前を選ぶ（例：`backup_2026-12-06`）
2. 次のコマンドを動かし、確認に `yes` と打つ

```bash
docker compose exec app bin/rails "app:restore[backup_2026-12-06]"
```

3. 画面を再読み込みする

データベースと保険の PDF が、両方とも戻ります。

### お知らせメールの設定（Gmail）

1. 送り元にする Google アカウントで、[2段階認証プロセス](https://myaccount.google.com/signinoptions/two-step-verification) をオンにする
2. [アプリパスワード](https://myaccount.google.com/apppasswords) の画面で、名前（例：家計簿）を入れて作る。表示された16文字が、アプリパスワード（この画面を閉じると二度と見られない）
3. `.env` に次の4行を書く（アプリパスワードは、空白を取り除いた16文字）

```
MAIL_ENABLED=true
GMAIL_ADDRESS=（送り元の Gmail のアドレス）
GMAIL_APP_PASSWORD=（アプリパスワード）
NOTIFY_TO=（送り先1）,（送り先2）
```

4. `docker compose up -d --force-recreate app` で箱を作り直す（`.env` を変えたときは、作り直さないと読み込まれない）
5. 届くか確かめる：`docker compose exec app bin/rails app:test_mail`（送り先にテストのメールが1通届く）

送り先をあとから足すときは、`NOTIFY_TO` にカンマで区切って足し、4・5 をもう一度行います。

## AWS に載せる（課題の確認のときだけ）

課題の確認のあいだだけ、AWS の EC2（Rails・nginx・certbot）と RDS（MySQL）にアプリを載せます。**本物の家計のデータは入れず、ダミーデータだけを使います。** 確認が終わったら消します。設計は [D-9 AWS デプロイ設計](docs/design/D9_aws.md) を見てください。

### 費用の目安（東京リージョン）

| 1時間 | 1か月（ずっと動かした場合） | 3日間 |
|---|---|---|
| 約0.058ドル（約9円） | 約6,600円 | 約650円 |

EC2 t4g.small・RDS db.t4g.micro・公開用の IP アドレス・ディスク 20GB×2 の合計です（2026年12月、1ドル＝155円）。

### 必要なもの

- AWS のアカウントと、AWS CLI のログイン（`aws sts get-caller-identity` が通ること）
- Terraform 1.10 以上

### 1. AWS に作る（Terraform）

```bash
# EC2 に入るための、このアプリ専用の SSH の鍵を作る（最初の1回だけ）
ssh-keygen -t ed25519 -f ~/.ssh/household_finances_ed25519 -N ""

cd infra
cp terraform.tfvars.example terraform.tfvars
# terraform.tfvars に、家の IP アドレス（curl https://checkip.amazonaws.com）と
# RDS のパスワード（openssl rand -hex 16）を書く。このファイルはリポジトリに入れない

terraform init
terraform plan -out=tfplan   # 作られるもの（EC2・RDS・セキュリティグループ2つ・キーペア）を確かめる
terraform apply tfplan       # 実際に作る（5分ほど）。ここから料金がかかる
terraform output             # EC2 の IP・アプリのアドレス・RDS の場所が表示される
```

### 2. AWS 用の .env を作る（自分の PC で）

[`.env.example`](.env.example) の下半分を見ながら、`.env.aws` を作ります（リポジトリには入れない）。

| 名前 | 書く値 |
|---|---|
| `DB_PASSWORD` | `terraform.tfvars` の `db_password` と同じ値 |
| `DB_USERNAME` | `admin` |
| `DB_HOST` | `terraform output` の `db_host` |
| `APP_DOMAIN` | `terraform output` の `app_domain`（例：`54-248-26-101.nip.io`） |
| `APP_PASSWORD_HASH` | **AWS 専用の**パスワードから作る（自宅とは別にする。先生などに伝えることがあるため） |
| `SECRET_KEY_BASE` | `openssl rand -hex 64` で作った値 |

`MAIL_ENABLED=false`（メールは送らずログに残す）・`APP_HTTPS=true`・バックアップしない、は `docker-compose.aws.yml` で決めてあります。

### 3. EC2 に載せて起動する

```bash
# リポジトリを取ってきて、.env をコピーする
ssh -i ~/.ssh/household_finances_ed25519 ec2-user@（EC2 の IP） \
  'git clone https://github.com/JunUemura86/Household_Finances-AI-Course-Beginner-Final-Assignment-.git app'
scp -i ~/.ssh/household_finances_ed25519 .env.aws "ec2-user@（EC2 の IP）:app/.env"

# ここからは EC2 の中で
ssh -i ~/.ssh/household_finances_ed25519 ec2-user@（EC2 の IP）
cd app
docker compose -f docker-compose.aws.yml up -d --build   # 箱を作って起動する（数分）
```

- 起動した時点では、証明書がまだないので nginx は HTTP だけで動きます（開くと「証明書をまだ取っていません」と出る）
- 画面のファイルは、箱を作るときに中で作られます（EC2 に Node を入れる必要はない）

### 4. 証明書を取って HTTPS にする

```bash
docker compose -f docker-compose.aws.yml run --rm -T --entrypoint certbot certbot \
  certonly --webroot -w /var/www/certbot -d （APP_DOMAIN の値） \
  --agree-tos --register-unsafely-without-email --non-interactive
docker compose -f docker-compose.aws.yml restart nginx   # 証明書を見つけて HTTPS の設定に切り替わる
```

- 証明書は Let's Encrypt の無料のもの（期限90日）。そのあとは certbot が12時間ごとに確かめて自動で取り直し、nginx も12時間ごとに読み込み直します
- 取り直しの練習は `… certbot renew --dry-run --no-random-sleep-on-renew --webroot -w /var/www/certbot`。`--no-random-sleep-on-renew` を付けないと、わざと最大8分ほど待ってから動きます
- Mac から SSH ごしに1行で動かすときは、`docker compose run` に `-T` を付けます（付けないと、結果が返ってこなくなります）

### 5. ダミーデータを入れて確かめる

```bash
docker compose -f docker-compose.aws.yml exec -e DEMO_DATA_OK=yes app bin/rails app:demo_data
```

`https://（APP_DOMAIN の値）` を PC とスマホで開き、AWS 専用のパスワードでログインして確かめます。

### 6. 消す（確認が終わったら）

```bash
cd infra
terraform destroy      # EC2・RDS などをまとめて消す（RDS の写しは残さない設定）
terraform state list   # 何も表示されなければ、Terraform が作ったものは全部消えた
# AWS 側にも残っていないかを確かめる（どれも空なら OK）
aws ec2 describe-instances --filters Name=tag:Project,Values=household-finances Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId'
aws rds describe-db-instances --query "DBInstances[?DBInstanceIdentifier=='household-finances-db'].DBInstanceIdentifier"
aws rds describe-db-snapshots --query "DBSnapshots[?starts_with(DBInstanceIdentifier,'household-finances')].DBSnapshotIdentifier"
```

次の日に、AWS の請求の画面で料金が増えていないことも確かめます。

## フォルダ構成

```
Household_Finances/
├── docs/
│   ├── requirements/   要件定義書
│   ├── design/         設計書（D-1〜D-9）
│   └── images/         README の画像
├── frontend/           画面（Vue ＋ TypeScript ＋ webpack）
│   ├── src/
│   │   ├── views/        画面（1画面に1ファイル。入力の枠もここ）
│   │   ├── components/   全画面で共通の部品（メニューのタブ・確認画面・ⓘ ボタン・アイコンなど）
│   │   ├── api/          サーバーの API を呼ぶ処理
│   │   ├── router/       画面の切り替え（どの住所でどの画面を出すか）
│   │   ├── styles/       全体の見た目（共通の CSS と Naive UI の色の設定）
│   │   ├── types/        データの形と、コードと日本語の対応
│   │   ├── utils/        日付・金額の表示などの小さな処理
│   │   └── glossary/     用語集（ⓘ の説明）
│   └── tests/            画面のテスト（Jest）
├── backend/            サーバー（Rails）
│   ├── app/controllers/  API の窓口（api/）と、画面の入り口を返す窓口
│   ├── app/models/       データとその決まり
│   ├── app/services/     CSV の読み込み・ローンの計算・固定費の記録・メール・バックアップ
│   ├── app/jobs/         毎時の処理
│   ├── lib/              作り物のデータを入れる処理と、管理用のコマンド（tasks/）
│   ├── config/           設定（住所の振り分けは routes.rb）
│   ├── test/             テスト（Minitest）
│   └── Dockerfile        Rails を動かす箱の作り方
├── infra/              AWS に作るもの（Terraform）
├── nginx/              AWS のときだけ使う nginx の設定（HTTPS）
├── docker-compose.yml  自宅用：Rails と MySQL をまとめて起動する設定
├── docker-compose.aws.yml  AWS 用：Rails・nginx・certbot をまとめて起動する設定
├── Dockerfile.aws      AWS 用の Rails の箱の作り方（画面のファイルも箱の中で作る）
└── .env.example        秘密の値の名前だけを書いた見本
```

詳しくは [D-7 フォルダ構成・開発のルール](docs/design/D7_structure_rules.md) を見てください。

## 開発の進め方

- 変更は「Issue → ブランチ → PR → スカッシュマージ」で進める。main に直接コミットしない
- コミットメッセージ・コメント・画面の文字は日本語。プログラムの名前は英語
- パスワード・アカウント番号・カードの明細などの秘密の値や本物のデータは、リポジトリに入れない（[`.gitignore`](.gitignore)）
- テストは、お金の計算（ローン・固定費・費目の分け方）と CSV の読み込みを重点的に書いている。サーバー約340件・画面11件のテストと、書き方のチェック（RuboCop・ESLint など）を、PR を出す前に手元で全部通す（[D-8 テスト方針](docs/design/D8_testing.md)）

## 進み具合

| 段階 | 状態 | PR |
|---|---|---|
| 要件定義 | 完了 | #2 |
| 設計 | 完了 | #5 |
| 画面モック | 完了 | #7 |
| 本番のアプリ（サーバー・画面とのつなぎ込み・テスト） | 完了（段階1〜13。自宅で使い始めた） | #10〜#36 |
| 画面の見た目の作り直し（Naive UI） | 完了 | #38〜#48 |
| 画面のファイルの分割読み込み | 完了 | #50 |
| README の作り直し（画面イメージ・操作動画） | 完了 | #52 |
| AWS へのデプロイ（段階14） | 完了（EC2 ＋ RDS に HTTPS で載せ、PC とスマホで確かめた） | #54 |

## ドキュメント

| ドキュメント | 中身 |
|---|---|
| [要件定義書](docs/requirements/README.md) | 目的・作らないもの・ユースケース・機能一覧・画面一覧・ER図・テーブル定義・非機能要件 |
| [設計書](docs/design/README.md) | 技術選定・システム構成・画面設計・API 設計・データベース設計・主な処理・フォルダ構成と開発のルール・テスト方針・AWS デプロイ設計 |

## 課題の要件との対応

| 課題の要件 | このアプリでの対応 | 関係するドキュメント |
|---|---|---|
| シングルページアプリケーション（SPA）であること | Vue と Vue Router で作り、最初に1枚のページを読み込んだあとは、ページを読み直さずに画面を切り替える。データは API（JSON）でやり取りする | [D-1](docs/design/D1_tech_stack.md)、[D-4](docs/design/D4_api.md)、[D-7 1-4](docs/design/D7_structure_rules.md) |
| 画面は TypeScript で作り、React・Vite・Tailwind を使わない | Vue 3 ＋ TypeScript、まとめる道具は webpack、画面の部品は Naive UI（並べ方と細かい見た目は自分で書いた CSS）。入れた道具の中にも Vite・React・Tailwind が入っていないことを確かめている | [D-1](docs/design/D1_tech_stack.md)、[D-7 3-1](docs/design/D7_structure_rules.md) |
| サーバーに Java・Spring Boot・Gradle・PostgreSQL を使わない | Ruby on Rails ＋ MySQL 8.4 | [D-1](docs/design/D1_tech_stack.md) |
| AWS は EC2 と RDS だけを使う | Rails を EC2、データベースを RDS に置く。HTTPS は ACM ではなく、EC2 の中の nginx ＋ certbot で実現する。Terraform の記録も S3 ではなく自分の PC に置く | [D-9](docs/design/D9_aws.md) |
