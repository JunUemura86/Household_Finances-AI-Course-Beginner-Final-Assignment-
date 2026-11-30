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
├── docker-compose.yml    Rails と MySQL をまとめて起動する設定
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
│   ├── models/            テーブルごとの部品（T-01〜T-21）と、入力のチェック
│   ├── services/          込み入った処理（D-6 で決めたもの）
│   ├── jobs/              毎朝の処理（D-6 1・2）
│   └── mailers/           お知らせメール（D-6 2-2）
├── config/                設定（毎朝の処理の予定もここ）
├── db/
│   ├── migrate/           テーブルを作る・変える手順（D-5）
│   └── seeds.rb           最初に入れておくデータ（D-5 4-6）
├── public/                できあがった画面のファイルを置く場所（1-4）
├── storage/               保険の PDF（リポジトリには入れない）
└── test/                  テスト（D-8 で決める）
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
│   └── styles/          色・文字の大きさなど全体の見た目（D-3 4）
├── package.json         使う道具の一覧
├── tsconfig.json        TypeScript の設定
└── webpack.config.js    webpack の設定
```

### 1-4. 画面のファイルの届け方

- 作っている途中は、webpack の開発用サーバーで画面を動かす（D-2）
- 完成したら、webpack が画面のファイルをまとめて backend/public/ に出力する。Rails はそれをそのままブラウザに届ける
- `/api/` で始まらない住所は、すべて画面の入り口（index.html）を返すように Rails を設定する。ブラウザで画面の途中の住所（例：`/loans/3`）を直接開いても表示できるようにするため

### 1-5. リポジトリに入れないもの（.gitignore）

| もの | 理由 |
|---|---|
| `.env` | 秘密の値（パスワードのハッシュ、Gmail のアプリパスワード など：NF-07） |
| `backend/storage/` | 保険の PDF（本物の書類） |
| `backend/public/` の中の、できあがった画面のファイル | 元のファイル（frontend/）から作り直せるため |
| `frontend/node_modules/` | 道具の本体。`package.json` から入れ直せるため |
| `*.csv` | カードの明細（本物の家計のデータ）を、うっかり入れないように |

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

## 改訂履歴

| 日付 | 内容 | 理由 |
|---|---|---|
| 2026-11-30 | 新規作成（1. フォルダ構成） | D-7 の1回目で決まったため |
| 2026-11-30 | 2. 名前の付け方・書き方のルールを追加（ESLint・Prettier の追加を含む） | D-7 の2回目で決まったため |
