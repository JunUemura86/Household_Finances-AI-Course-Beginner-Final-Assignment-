# D-7 フォルダ構成・開発のルール

ソースコードをどこに置くか、名前をどう付けるか、どの道具のどのバージョンを使うかの決まりです。

## 1. フォルダ構成

### 1-1. 全体

画面（Vue）とサーバー（Rails）を、1つのリポジトリの中で別々のフォルダに分ける。使う言語も道具も違う（TypeScript と Ruby）ので、混ぜるとどのファイルがどちらのものか分かりにくくなるため。

```
Household_Finances/
├── docs/                 設計書・要件定義書
├── backend/              サーバー（Rails）
├── frontend/             画面（Vue ＋ TypeScript ＋ webpack）
├── infra/                AWS に作るものを書いた Terraform のファイル（D-9 3）
├── docker-compose.yml    自宅用：Rails と MySQL をまとめて起動する設定
├── docker-compose.aws.yml  AWS 用：Rails・nginx・certbot を起動する設定（D-9 3-3）
├── Dockerfile.aws        AWS 用の Rails の箱の作り方。画面のファイルも箱の中で作る（D-9 3-3）
├── nginx/                AWS のときだけ使う nginx の設定。証明書の有無で HTTP だけ／HTTPS を選ぶ（D-9 2-2）
├── .env.example          秘密の値の「名前だけ」を書いた見本（値は書かない）
├── .gitignore            リポジトリに入れないものの一覧
└── README.md
```

### 1-2. backend/（Rails）

Rails の標準の形に、services/ を足す。

```
backend/
├── app/
│   ├── controllers/api/   API の窓口（API-01〜API-65）。1つの「もの」に1ファイル
│   ├── controllers/frontend_controller.rb  画面の入り口（index.html）を返す窓口（1-4）
│   ├── models/            テーブルごとの部品（T-01〜T-21）と、入力のチェック
│   ├── models/concerns/   いくつかのモデルで共通の処理（消すときのルール Hideable・並び順 Sortable）
│   ├── services/          込み入った処理（D-6 で決めたもの）
│   ├── jobs/              毎朝の処理（D-6 1・2）
│   └── mailers/           お知らせメール（D-6 2-2）
├── config/                設定（毎朝の処理の予定もここ）
├── db/
│   ├── migrate/           テーブルを作る・変える手順（D-5）
│   └── seeds.rb           最初に入れておくデータ（D-5 4-6）
├── public/                できあがった画面のファイルを置く場所（1-4）
├── storage/               保険の PDF（リポジトリには入れない）
├── test/                  テスト（D-8 で決める）
├── Dockerfile             Rails を動かす箱の作り方（D-2）
├── .gitignore             Rails 側でリポジトリに入れないもの（1-5）
└── .ruby-version          Ruby のバージョン（3-1）
```

**services/ に置く部品**

| 部品 | 中身 | D-6 |
|---|---|---|
| 返済予定表の計算 | ローンの計算のすべて（試算も含む） | 4 |
| CSV の読み込み | ファイルを読む・重複を数える・振り分ける | 3 |
| 固定費の記録 | 記録する日を探して収支を作る | 2-1 |
| 更新日のお知らせ | 送るものを選んでメールを送る | 2-2 |
| バックアップ | データベースと PDF をコピーする | 2-3 |

- 窓口（controllers）や毎朝の処理（jobs）は、これらの部品を呼ぶだけにする。D-6 4-1 の「計算する部品は1つ」を守り、どこから呼んでも同じ結果になるようにするため

### 1-3. frontend/（Vue）

```
frontend/
├── src/
│   ├── main.ts          画面の入り口
│   ├── router/          メニューと画面の切り替え（SC-01〜SC-16）
│   ├── views/           画面（1画面に1ファイル）
│   ├── components/      全画面で共通の部品（確認画面、ⓘ ボタン など：D-3 3）
│   ├── api/             サーバーの API を呼ぶ部品（API-01〜API-65）
│   ├── types/           データの形の定義（TypeScript の型。D-4 の JSON の形）
│   ├── glossary/        用語集（ⓘ の説明の文：F-36）
│   ├── utils/           金額の表示・コピーなど、小さな関数
│   ├── mock/            画面モック用の作り物のデータ（本番では api/ に置き換える）
│   └── styles/          色・文字の大きさなど全体の見た目（D-3 4）
├── package.json         使う道具の一覧
├── tsconfig.json        TypeScript の設定
└── webpack.config.js    webpack の設定
```

### 1-4. 画面のファイルの届け方

- 作っている途中は、webpack の開発用サーバーで画面を動かす（D-2）。入口は 8081 番（8080 はほかのアプリと重なりやすいため）
- 完成したら、webpack が画面のファイルをまとめて backend/public/ に出力する。Rails はそれをそのままブラウザに届ける
- 画面のファイルは、メニューのまとまりごと（家計簿・資産・保険・ローン・設定）に分け、その画面を初めて開いたときに読み込む（分割読み込み）。最初に読み込むのは、画面の枠・ホーム・ログインと共通の部品だけにする。全画面を1つにまとめると約 1,146KB になり、最初の表示が遅くなるため（分けると最初のファイルは約 417KB）
- build のたびに、前の build で出た古いファイルを backend/public/ から消す（robots.txt は残す）。分けたファイルが build ごとにたまらないようにするため
- 画面を開いたままの間に新しい build をすると、まだ開いていない画面のファイルが見つからなくなる。そのときは、開こうとした画面の住所でページを1回だけ自動で読み込み直す（何度も繰り返さないよう、読み込み直したことをそのタブの中だけ覚えておく）
- `/api/` で始まらない住所は、すべて画面の入り口（index.html）を返すように Rails を設定する。ブラウザで画面の途中の住所（例：`/loans/3`）を直接開いても表示できるようにするため
- 画面の入り口は `frontend_controller.rb` が返す。画面のファイルをまだ作っていない（`npm run build` をしていない）ときは、その旨を日本語で表示する
- 次の住所は、画面の入り口を返さない

| 住所 | 返すもの | 理由 |
|---|---|---|
| `/api/` で始まり、どの API にも当たらないもの | 404 と「見つかりません」の JSON（D-4 1-5） | API の呼び間違いを、画面の入り口と取り違えないため |
| `/rails/` で始まるもの | Rails の標準の動き | 保険の PDF の受け渡しなど、Rails の内部で使う住所のため |
| `/up` | Rails が動いているかの確認（Rails の標準） | － |

### 1-5. リポジトリに入れないもの（.gitignore）

| もの | 理由 |
|---|---|
| `.env` | 秘密の値（パスワードのハッシュ、Gmail のアプリパスワード など：NF-07） |
| `backend/storage/` | 保険の PDF（本物の書類） |
| `backend/public/` の中の、できあがった画面のファイル | 元のファイル（frontend/）から作り直せるため |
| `frontend/node_modules/` | 道具の本体。`package.json` から入れ直せるため |
| `*.csv` | カードの明細（本物の家計のデータ）を、うっかり入れないように |
| `infra/` の state（`*.tfstate`）と、値を書いたファイル（`*.tfvars`） | データベースのパスワードや、家の IP アドレスが入るため（D-9 3-2） |
| `backend/log/`・`backend/tmp/` の中身 | 動かすたびにできるファイルのため |
| `backend/config/master.key` | Rails の秘密の鍵。credentials は使わない（3-2）ので作らないが、もしできても入らないようにするため |

- Rails 側のものは `backend/.gitignore`、それ以外はリポジトリの一番上の `.gitignore` に書く

## 2. 名前の付け方・書き方のルール

### 2-1. 言葉の使い分け

| もの | 言葉 | 例 |
|---|---|---|
| プログラムの名前（ファイル・部品・変数） | 英語 | `loan_schedule_calculator.rb` |
| コメント（プログラムの中の説明書き） | 日本語 | `# 同じ明細は数で比べる（D-6 3-3）` |
| 画面に出す文字 | 日本語（NF-12） | 「保存しました」 |
| コミットメッセージ | 日本語 | 「収支一覧の画面を追加」 |

- コメントには、関係する設計書の番号（D-6 3-3、API-05、T-07 など）を書く。あとで「なぜこう作ったか」を設計書でたどれるようにするため

### 2-2. 名前の書き方

それぞれの言語で、一般的に使われている書き方に合わせる。

| 場所 | もの | 書き方 | 例 |
|---|---|---|---|
| Rails | ファイル名・変数 | 小文字＋アンダーバー（スネークケース） | `csv_importer.rb`、`base_balance` |
| Rails | 部品（クラス）の名前 | 単語の頭を大文字（パスカルケース） | `CsvImporter` |
| Vue | 画面・部品のファイル名 | パスカルケース | `LoanDetailView.vue` |
| TypeScript | 変数・関数 | 2語目から頭を大文字（キャメルケース） | `formatYen` |
| TypeScript | 型の名前 | パスカルケース | `Transaction` |

- 例外：API でやり取りするデータの項目名（`base_balance` など）は、TypeScript の中でもスネークケースのまま使う。D-4 1-2 で「画面側で名前を付け替えない」と決めたため
- 例外：Rails がすでに使っている名前と重なるものは、テーブル・項目・コードの名前は設計書のままにし、Rails のプログラムの中の呼び名だけを変える

| 重なった名前 | プログラムの中の呼び名 | 場所 |
|---|---|---|
| `transaction`（収支の費目から収支をたどる名前） | `parent_transaction` | T-11 |
| 記録のしかたのコード `recurring`（固定費へのつながりと重なる） | `source_recurring?` など、頭に `source_` を付ける | T-07 |
| 繰上返済の型のコード `reduce` | `prepay_type_reduce?` など、頭に `prepay_type_` を付ける | T-20 |

### 2-3. services/ の部品の名前

| 部品 | 名前 |
|---|---|
| 返済予定表の計算 | `LoanScheduleCalculator` |
| CSV の読み込み | `CsvImporter` |
| 固定費の記録 | `RecurringRecorder` |
| 更新日のお知らせ | `InsuranceNotifier` |
| バックアップ | `BackupRunner` |

### 2-4. 画面のファイル名と住所（URL）

| 画面 | ファイル（frontend/src/views/） | ブラウザの住所 |
|---|---|---|
| SC-01 ホーム | `HomeView.vue` | `/` |
| SC-02 収支一覧 | `TransactionListView.vue` | `/transactions` |
| SC-03 収支の入力・編集 | `TransactionFormDialog.vue` | （一覧の上に重ねるので住所なし） |
| SC-04 CSV 取り込み | `CsvImportView.vue` | `/transactions/import` |
| SC-05 レポート | `ReportView.vue` | `/reports` |
| SC-06 予算 | `BudgetView.vue` | `/budgets` |
| SC-07 固定費 | `RecurringListView.vue` | `/recurrings` |
| SC-08 資産 | `AssetView.vue` | `/assets` |
| SC-09 保険一覧 | `InsuranceListView.vue` | `/insurances` |
| SC-10 保険の詳細・登録・編集 | `InsuranceDetailView.vue` | `/insurances/:id`、`/insurances/new` |
| SC-11 ローン一覧 | `LoanListView.vue` | `/loans` |
| SC-12 ローンの詳細・登録・編集 | `LoanDetailView.vue` | `/loans/:id`、`/loans/new` |
| SC-13 繰上返済の試算 | `LoanSimulationView.vue` | `/loans/simulation` |
| SC-14 口座・カードの管理 | `AccountSettingsView.vue` | `/settings/accounts` |
| SC-15 選択肢の管理 | `OptionSettingsView.vue` | `/settings/options` |
| SC-16 ログイン | `LoginView.vue` | `/login` |

- 画面は名前の最後を `View`、一覧の上に重ねて出すものは `Dialog` にそろえる
- 固定費の追加・編集（SC-07 の上に重ねるもの）は `RecurringFormDialog.vue` のように、同じ決まりで名前を付ける

### 2-5. コードと日本語の対応は1か所にまとめる

- `expense` →「支出」のようなコードと日本語の対応（D-5 2-1）は、画面側の1つのファイルにまとめる。同じ言葉が画面ごとにばらばらに書かれて、表記が揺れないようにするため

### 2-6. 書き方をそろえる道具

| 場所 | 道具 | 何をするか | 入れ方 |
|---|---|---|---|
| Rails | RuboCop | 書き方のずれや、よくある書き間違いを教えてくれる | Rails で新しくアプリを作ると最初から入っている |
| 画面 | ESLint | TypeScript・Vue の書き間違いを見つける | 追加する |
| 画面 | Prettier | 字下げ・空白などの書き方を自動でそろえる | 追加する |

- ESLint・Prettier は React・Vite などを使っておらず、課題の決まりに反しない（D-1 決まりごと）

## 3. 使う道具のバージョンと、秘密の値の扱い

### 3-1. 使う道具のバージョン

2026年11月30日に調べた、その時点の最新の安定版をもとに決めた。

| 道具 | 使うバージョン | 決めた理由 |
|---|---|---|
| Ruby | 4.0 系（調べた時点の最新は 4.0.10） | 4.0 が安定版。4.1 はまだ試験版 |
| Ruby on Rails | 8.1 系（同 8.1.4.1） | 8.1 が安定版 |
| MySQL | 8.4 系（同 8.4.13） | 長く使える版（LTS）で、2029年4月まで修正が出る。AWS の RDS も対応済み |
| Node.js | 26 系（同 26.13.1） | 長く使える版（Active LTS） |
| Vue | 3.5 系（同 3.5.46） | 3.6 はまだ試験版 |
| TypeScript | 6.0 系（2026年12月1日に入れたのは 6.0.3） | 下の注意 |
| webpack | 5 系（同 5.113.0） | 6 は出ていない |

**TypeScript についての注意**

- TypeScript 7 は中身が新しく作り直された版で、webpack で TypeScript を読む道具（ts-loader）や Vue の型チェックの道具（vue-tsc）が、まだ対応していない可能性がある
- 作り始めるときにこの2つが 7 に対応しているかを確かめ、対応していなければ 6.0 系を使う。決めた結果は、この表と D-1 に書き足す
- 結果（2026年12月1日、画面モックを作り始めたとき）：ESLint で TypeScript を確かめる道具（typescript-eslint）が「TypeScript 6.1 より前」にしか対応していなかったため、6.0 系に決めた。typescript-eslint が 7 に対応したら、7 に上げることを提案する

**そのほかの道具**

- Vue Router・Chart.js・ESLint・Prettier など細かい道具は、作り始めるときの最新の安定版にする
- 入れたバージョンは、次のファイルに自動で記録されるので、設計書には書かない

| ファイル | 何が記録されるか |
|---|---|
| `backend/Gemfile.lock` | Rails 側の道具のバージョン |
| `frontend/package-lock.json` | 画面側の道具のバージョン |

**バージョンを固定する場所と、上げるときのルール**

| 項目 | 決め方 |
|---|---|
| 固定する場所 | Ruby は `.ruby-version`、Node.js は `.node-version`、MySQL は `docker-compose.yml` に番号を書く。誰がいつ作り直しても同じバージョンになるようにするため |
| 小さな更新（4.0.10 → 4.0.11 など） | 安全のための修正なので、気づいたら上げてよい |
| 大きな更新（4.0 → 4.1 など） | 動きが変わることがあるので、上げる前に提案して確認を取る |

### 3-2. 秘密の値の扱い（.env）

- 秘密の値や PC ごとの値は `.env` に書き、リポジトリには入れない（D-2、NF-07）
- リポジトリには、名前だけを書いた見本 `.env.example` を入れる

| 名前 | 中身 | 種類 |
|---|---|---|
| `APP_PASSWORD_HASH` | 家族共通のパスワードを、元に戻せない形にしたもの（NF-16） | 秘密 |
| `SECRET_KEY_BASE` | ログインの入館証（Cookie）を偽造されないようにするための鍵 | 秘密 |
| `DB_PASSWORD` | データベースのパスワード | 秘密 |
| `GMAIL_ADDRESS` | お知らせメールを送る Gmail のアドレス | 秘密 |
| `GMAIL_APP_PASSWORD` | Gmail のアプリパスワード（NF-18） | 秘密 |
| `NOTIFY_TO` | お知らせメールの送り先（夫婦2人。カンマで区切る） | 秘密 |
| `BACKUP_DIR` | バックアップ先のフォルダ（NF-21）。空白が入るときは `'…'` で囲む。`docker-compose.yml` が箱の中の `/backup` につなぐ | PC ごとの値 |
| `DB_HOST`・`DB_USERNAME` | データベースの場所と、つなぐときの名前。自宅では書かない（`db`・`root` になる）。AWS では RDS の場所と `admin` | 動かす場所ごとの値 |
| `APP_DOMAIN` | アプリのアドレス（例：`13-112-45-6.nip.io`）。AWS のときだけ書き、これ以外の名前で来た依頼を断る（D-9 3-3） | 動かす場所ごとの値 |
| `APP_HTTPS` | HTTPS で動かすか。AWS のときだけ `true` にし、Cookie を HTTPS のときだけ送る（D-9 2-4） | 動かす場所ごとの値 |
| `MAIL_ENABLED` | お知らせメールを送るか。自宅では `true`、AWS では `false`（送らずにログに残す：D-9 3-5） | 動かす場所ごとの値 |

- パスワードのハッシュは、パスワードを打ち込むと作ってくれる小さな手順を用意し、README に使い方を書く。パスワードそのものは、どこにも保存しない
  - 手順：`docker compose exec app bin/rails app:password_hash`（`backend/lib/tasks/app.rake`）。打った文字は画面に出さない
  - ハッシュには `$` が入る。Docker は `.env` の `$` を別の値に読み替えるので、`APP_PASSWORD_HASH='…'` のように `'…'` で囲んで書く。手順が出す1行は、最初からこの形にする
- `.env` を変えたら、`docker compose up -d --force-recreate app` で箱を作り直して読み込ませる（起動し直すだけでは読み込まれない）
- Rails の「暗号化した設定ファイル（credentials）」は使わない。D-2 で `.env` に決めていて、秘密の値の置き場所を1つにまとめたいため

## 用語の説明

| 用語 | 説明 |
|---|---|
| リポジトリ | ソースコードと、その変更の記録をまとめて入れておく場所 |
| controllers | Rails で、API の窓口になる部品 |
| models | Rails で、テーブル1つを表す部品。入力のチェックもここで行う |
| services | 込み入った処理を、窓口から切り離して置く部品（Rails の標準にはないが、よく使われる置き方） |
| migrate（マイグレーション） | テーブルを作る・変える手順を書いたファイル |
| .gitignore | Git に「このファイルはリポジトリに入れない」と伝える一覧 |
| node_modules | 画面を作るための道具の本体が入るフォルダ |
| スネークケース | 小文字の単語をアンダーバーでつなぐ書き方（`base_balance`） |
| パスカルケース | 単語の頭をすべて大文字にしてつなぐ書き方（`CsvImporter`） |
| キャメルケース | 2語目から単語の頭を大文字にしてつなぐ書き方（`formatYen`） |
| クラス | プログラムの部品のひとまとまり |
| LTS | 長い期間、修正版が出続ける版（Long Term Support） |
| lock ファイル | 実際に入れた道具のバージョンを、自動で記録しておくファイル |
| .env | 秘密の値や PC ごとの値を書いておくファイル。リポジトリには入れない |

## 改訂履歴

| 日付 | 内容 | 理由 |
|---|---|---|
| 2026-11-30 | 新規作成（1. フォルダ構成） | D-7 の1回目で決まったため |
| 2026-11-30 | 2. 名前の付け方・書き方のルールを追加（ESLint・Prettier の追加を含む） | D-7 の2回目で決まったため |
| 2026-11-30 | 3. 使う道具のバージョンと、秘密の値の扱いを追加し、D-7 を完成 | D-7 の3回目で決まったため |
| 2026-12-01 | 3-2 の .env の一覧に APP_HTTPS を追加 | D-9 で、AWS のときだけ HTTPS の設定にすると決めたため |
| 2026-12-01 | 1-1 に infra/ と docker-compose.aws.yml、1-5 に Terraform の state などのファイル、3-2 に MAIL_ENABLED を追加 | D-9 で、AWS の作り方とメールの扱いが決まったため |
| 2026-12-01 | TypeScript を 6.0 系に決めた（3-1）。1-3 に utils/・mock/ を追加し、1-4 に開発用サーバーの入口（8081 番）を追記 | 画面モックを作り始めたときに確かめた結果。typescript-eslint が TypeScript 7 に対応していなかったため。8080 がほかのアプリと重なったため |
| 2026-12-02 | 1-2 に frontend_controller.rb・Dockerfile・.gitignore・.ruby-version を追加。1-4 に画面の入り口を返さない住所を追記。1-5 に log/・tmp/・master.key と、.gitignore の分け方を追記 | 本番のアプリの段階1（Issue #9）で Rails の土台を作り、実際の形が決まったため |
| 2026-12-03 | 2-2 に、Rails がすでに使っている名前と重なるときの呼び名の決まりを追加 | 本番のアプリの段階2（Issue #11）で、transaction・recurring・reduce が Rails の名前と重なったため |
| 2026-12-03 | 3-2 に、パスワードのハッシュを作る手順の名前と、.env に '…' で囲んで書く理由を追記 | 本番のアプリの段階3（Issue #13）で手順を作り、Docker が $ を読み替えると分かったため |
| 2026-12-03 | 1-2 に models/concerns/（Hideable・Sortable）を追加 | 本番のアプリの段階4（Issue #15）で、口座・カード・費目・保険の種類に共通の処理をまとめたため |
| 2026-12-06 | 3-2 に、BACKUP_DIR の書き方と、.env を変えたときの読み込ませ方を追記 | 本番のアプリの段階12（Issue #33）でバックアップとメールを設定したため |
| 2026-12-06 | 1-4 に、画面のファイルの分割読み込みと、build のたびに古いファイルを消すこと、ファイルが見つからないときに1回だけ読み込み直すことを追記 | Naive UI で全画面を作り直して画面のファイルが大きくなったため（Issue #49） |
| 2026-12-06 | 1-1 に Dockerfile.aws と nginx/ を追加。3-2 の DB_NAME を外し（使っていないため）、APP_DOMAIN を追加 | 段階14で実際に AWS に載せたため（#53） |
