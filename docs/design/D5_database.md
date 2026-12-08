# D-5 データベース設計

要件定義書の[テーブル定義（③-5）](../requirements/07_tables.md)を、MySQL 8 に実際に作れる形（型・制約・インデックス）に落とし込んだものです。

## 1. 共通のルール

### 1-1. 型の対応

| テーブル定義の型 | MySQL の型 | 説明 |
|---|---|---|
| 番号（id） | BIGINT | 大きな整数。Rails の標準 |
| 整数（金額など） | INT | 約21億まで入る。ローンの借入額でも足りる |
| 小数（金利） | DECIMAL(6,3) | 小数点以下3桁まで、誤差なく持てる形（例：0.475） |
| 文字（短いもの） | VARCHAR(255) | 名前・支出先など、255文字まで |
| 文字（長いもの） | TEXT | 加入目的・メモなど |
| 日付 | DATE | 2026-11-30 |
| 年月 | DATE（その月の1日） | 2026-11 は「2026-11-01」として持つ（1-2） |
| 日時 | DATETIME | 年月日と時刻 |
| はい・いいえ | BOOLEAN | true / false |
| コード（収入か支出か など） | VARCHAR(20) | `expense` などの英語のコードをそのまま入れる（D-4 4-1 と同じ） |

### 1-2. 年月の持ち方

- MySQL には「年月だけ」の型がないため、その月の1日の日付として持つ（11月 → 2026-11-01）
- 理由：日付として並べ替え・比べる・「3か月後」の計算がそのままできるため
- 画面・API では `"2026-11"` の形でやり取りし、変換はサーバーが行う

### 1-3. つながり（外部キー）の守り方

- テーブル同士のつながり（例：収支の費目＝T-05 の番号）を、外部キーとしてデータベースに覚えさせる。存在しない番号を入れたり、使われているものを消したりすると、データベースが止める
- 使われているもの（口座・カード・費目・保険の種類）は、アプリが「使われていれば非表示」のルール（D-4 3-11）で、そもそも消さない。データベースの止める仕組みと合わせて二重の守りにする
- 保険の保障内容・PDF、ローンの金利などの「中身」は、親（保険・ローン）を消すときにアプリが一緒に消す

### 1-4. そのほか

| 項目 | 決めたこと |
|---|---|
| 必須 | テーブル定義で「○」の項目は、空を許さない（NOT NULL）設定にする |
| 文字の種類 | utf8mb4 にする。日本語や絵文字も文字化けせずに入る |
| 日時の時間帯 | データベースには世界の標準時（UTC）で入れ、画面に出すときに日本時間に直す。Rails の標準のやり方で、NF-10（日本時間で扱う）も守れる。データベースの中を直接見ると9時間ずれて見えるが、画面ではすべて日本時間になる |
| 名前の付け方 | テーブル定義の英語名をそのまま使う（Rails の決まりと合っているため） |

## 2. コードの一覧と、追加・見直しするテーブル

### 2-1. コードの一覧

決まった値から選ぶ項目は、データベースにも API にも英語のコードを入れる。画面には日本語で表示する（D-4 4-1）。

| テーブル | 項目 | 画面の表示 → コード |
|---|---|---|
| T-05 費目・T-07 収支 | kind（収入か支出か） | 収入 → `income`、支出 → `expense` |
| T-07 収支 | source（記録のしかた） | 手入力 → `manual`、CSV → `csv`、固定費 → `recurring` |
| T-03 カード | company（カード会社） | 楽天カード → `rakuten` |
| T-16 通知の送信履歴 | notify_type（お知らせの種類） | 更新日 → `renewal`、満期日 → `maturity` |
| T-16 通知の送信履歴 | result（結果） | 成功 → `success`、失敗 → `failure` |
| T-17 ローン | loan_type（ローンの種類） | 住宅 → `housing`、自動車 → `car`、その他 → `other` |
| T-17 ローン | repayment_method（返済方法） | 元利均等 → `equal_payment`、元金均等 → `equal_principal` |
| T-17 ローン | rate_type（金利のタイプ） | 固定 → `fixed`、変動 → `variable` |
| T-20 実際の繰上返済 | prepay_type（型） | 期間短縮型 → `shorten`、返済額軽減型 → `reduce` |
| T-20 実際の繰上返済 | target（対象） | 毎月分 → `monthly`、ボーナス分 → `bonus` |

- カード会社は、テーブル定義では文字だったが、コードに変える。カード会社によって CSV の読み方が変わるので、プログラムで見分けやすくするため
- 保障内容の「金額の単位」（一時金・1日あたり など）は、自由に書けるほうが便利なので、コードにせず文字のままにする

### 2-2. PDF の保存（T-15 の見直し）

- D-1 で選んだ Active Storage（Rails の、ファイルを保存する仕組み）は、ファイル名・大きさ・保存場所を、自分専用のテーブルに自動で記録する
- そのため、T-15 の file_name（ファイル名）・stored_path（保存場所）・file_size（大きさ）は T-15 から消し、Active Storage に任せる
- T-15 は残し、「どの保険の PDF か」だけを持つ。テーブルの番号や API（`/api/insurance_pdfs/:id`）がそのまま使えるため
- 1ファイル10MB まで（NF-22）は、保存する前にアプリが確かめる
- PDF かどうかは、Active Storage が見分けた種類に加えて、ファイルの先頭が PDF の目印（`%PDF-`）で始まるかも確かめる。Active Storage は、中身に目印がない文字のファイルを名前の「.pdf」で PDF と見なしてしまうため
- PDF を開くときは、Rails の誰でも開ける住所（`/rails/active_storage/…`）は使わず、ログインを確かめる API-49 からファイルそのものを返す（保険の書類は個人情報のため）
- PDF を消すときは、ファイルもその場で消す（後回しの処理に任せない）

### 2-3. 新しく作るテーブル

| ID | テーブル | 中身 | 理由 |
|---|---|---|---|
| T-21 | login_locks（ログインのロック） | 続けて間違えた回数・ロックが解ける日時。1行だけのテーブル | 5回間違えたら5分ロック（NF-17）のために、回数を覚えておく場所が必要。アプリを起動し直しても数が消えないよう、データベースに置く |

- パスワードは家族で1つなので、ロックも家族全体で1つ（「夫だけロック」にはならない）
- 項目は要件定義書の[テーブル定義](../requirements/07_tables.md)に追加した

### 2-4. Rails が自動で作るテーブル（自分では設計しない）

| テーブル | 何に使うか |
|---|---|
| active_storage_ で始まる3つ | PDF のファイル名・大きさ・保存場所の記録（2-2） |
| solid_queue_ で始まる13個 | 毎朝9時の処理の予定と実行の記録（D-1 で選んだ Solid Queue） |
| schema_migrations・ar_internal_metadata | データベースの作りの変更の記録 |

- solid_queue_ のテーブルは、家計簿と**同じデータベース**に置く。Rails 8 の標準では別のデータベースに分けるが、バックアップ（D-6 2-3）が1回のコピーで済み、AWS の RDS もデータベース1つで済むため。家族2人の毎朝の処理なら、分けなくても速さは変わらない
- ログインの入館証は Cookie の中に入るので、テーブルはいらない
- 毎朝9時の処理を、PC が消えていた日の分もあとでまとめて行うために、記録用のテーブルがいるかは D-6 で決める（DQ-04）

## 3. 名義・口座・家計簿のテーブル（T-01〜T-11）

### 3-0. 表の見方

- どのテーブルにも、id（BIGINT・自動で付く番号）、created_at・updated_at（DATETIME）がある。下の表では省く
- 「空」の列：× は空を許さない（NOT NULL）、○ は空でもよい
- 「最初は true」は、何も入れずに作ったときの値（初期値）
- 一意制約は、同じ組み合わせを2つ入れさせない決まり

### 3-1. 名義・口座・カード

**T-01 members（名義）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| name | VARCHAR(255) | × | |
| sort_order | INT | × | |

**T-02 accounts（口座）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| member_id | BIGINT | × | 外部キー → members |
| bank_name | VARCHAR(255) | × | |
| label | VARCHAR(255) | × | |
| is_active | BOOLEAN | × | 最初は true |
| sort_order | INT | × | |

**T-03 cards（カード）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| member_id | BIGINT | × | 外部キー → members |
| company | VARCHAR(20) | × | コード（`rakuten`） |
| label | VARCHAR(255) | × | |
| debit_account_id | BIGINT | × | 外部キー → accounts |
| is_active | BOOLEAN | × | 最初は true |

**T-04 balances（月末残高）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| account_id | BIGINT | × | 外部キー → accounts |
| balance_month | DATE | × | その月の1日 |
| amount | INT | × | |

- 一意制約：account_id ＋ balance_month（同じ口座・同じ月は1つだけ）
- 項目名は、要件定義書では year_month だったが、balance_month に変えた。YEAR_MONTH は MySQL が自分で使う言葉（予約語）で、項目名に使うと書き間違いの原因になるため

### 3-2. 家計簿

**T-05 categories（費目）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| name | VARCHAR(255) | × | |
| kind | VARCHAR(20) | × | `income` / `expense` |
| is_active | BOOLEAN | × | 最初は true |
| sort_order | INT | × | |

**T-06 category_rules（振り分けルール）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| keyword | VARCHAR(255) | × | 一意制約（同じキーワードは1つだけ。API-06 で上書きするため） |
| category_id | BIGINT | × | 外部キー → categories |

**T-07 transactions（収支）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| date | DATE | × | インデックス（月ごとの一覧を速く出すため） |
| kind | VARCHAR(20) | × | `income` / `expense` |
| amount | INT | × | |
| payee | VARCHAR(255) | ○ | |
| account_id | BIGINT | ○ | 外部キー → accounts |
| card_id | BIGINT | ○ | 外部キー → cards |
| memo | TEXT | ○ | |
| source | VARCHAR(20) | × | `manual` / `csv` / `recurring` |
| csv_import_id | BIGINT | ○ | 外部キー → csv_imports |
| recurring_id | BIGINT | ○ | 外部キー → recurrings。固定費を消したら、データベースが自動で空にする（ON DELETE SET NULL） |

- 一意制約：recurring_id ＋ date（同じ固定費・同じ日付の収支は1つだけ）。recurring_id が空のもの（手入力・CSV）は対象外
- 固定費を消しても、記録された収支は残す（D-4 API-13）。収支が、消えた固定費を指したままにならないよう、自動で空にする

**T-08 csv_imports（取り込み履歴）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| card_id | BIGINT | × | 外部キー → cards |
| file_name | VARCHAR(255) | × | |
| imported_at | DATETIME | × | |
| row_count | INT | × | |
| skipped_count | INT | × | |

**T-09 budgets（予算）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| category_id | BIGINT | × | 外部キー → categories |
| target_month | DATE | ○ | 空なら毎月の金額 |
| amount | INT | × | |

**T-10 recurrings（固定費）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| name | VARCHAR(255) | × | |
| amount | INT | ○ | ローンから作られたものは空 |
| category_id | BIGINT | × | 外部キー → categories |
| account_id | BIGINT | × | 外部キー → accounts |
| cycle_months | INT | × | |
| pay_day | INT | × | 1〜31 |
| start_month | DATE | × | |
| end_month | DATE | ○ | |
| insurance_id | BIGINT | ○ | 外部キー → insurances。一意制約（1つの保険に固定費は1つ） |
| loan_id | BIGINT | ○ | 外部キー → loans。一意制約（1つのローンに固定費は1つ） |
| recorded_through | DATE | × | どの日まで記録したか。登録した日を入れ、自動で記録するたびに進める（D-6 2-1） |
| is_active | BOOLEAN | × | 最初は true |

**T-11 transaction_items（収支の費目）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| transaction_id | BIGINT | × | 外部キー → transactions |
| category_id | BIGINT | × | 外部キー → categories |
| amount | INT | ○ | 空なら均等に分ける |
| sort_order | INT | × | |

- 一意制約：transaction_id ＋ category_id（同じ収支に同じ費目は1つだけ）

### 3-3. インデックス

- 外部キーの項目には、MySQL が自動でインデックスを付ける
- 自分で付けるのは、収支の date だけ。10年分でも3万件ほどなので、これで十分速く動く（NF-06）

### 3-4. データベースでは守らず、アプリで確かめる決まり

| 決まり | データベースで守らない理由 |
|---|---|
| 収支は、口座とカードのどちらか一方だけを入れる | 2つの項目にまたがる決まりで、アプリで確かめるほうが分かりやすいメッセージを出せるため |
| CSV の重複チェック（同じカード・同じ日付・同じ支出先・同じ金額） | 同じ日に同じお店で同じ金額の買い物を、本当に2回することもあるため。手入力では禁止しない |
| 「毎月の予算」（target_month が空）は、同じ費目に1つだけ | MySQL の一意制約は、空の値どうしを「重複」とみなさないため |

## 4. 保険・ローン・ログインのテーブル（T-12〜T-21）

表の見方は 3-0 と同じ。

### 4-1. 保険

**T-12 insurance_types（保険の種類）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| name | VARCHAR(255) | × | |
| is_active | BOOLEAN | × | 最初は true |
| sort_order | INT | × | |

**T-13 insurances（保険）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| insurance_type_id | BIGINT | × | 外部キー → insurance_types |
| company | VARCHAR(255) | × | |
| product_name | VARCHAR(255) | × | |
| contractor_member_id | BIGINT | × | 外部キー → members |
| insured_name | VARCHAR(255) | × | |
| beneficiary_name | VARCHAR(255) | ○ | |
| purpose | TEXT | × | 長い文章が入るため |
| coverage_period | VARCHAR(255) | ○ | |
| start_date | DATE | × | |
| renewal_date | DATE | ○ | |
| maturity_date | DATE | ○ | |
| premium | INT | × | |
| premium_cycle_months | INT | × | 0＝一括払い済み |
| payment_account_id | BIGINT | ○ | 外部キー → accounts |
| pay_day | INT | ○ | 引き落とし日（1〜31）。口座から払うときだけ入れる（アプリで確かめる） |
| payment_card_id | BIGINT | ○ | 外部キー → cards |
| memo | TEXT | ○ | |
| is_active | BOOLEAN | × | 最初は true |

**T-14 insurance_coverages（保障内容）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| insurance_id | BIGINT | × | 外部キー → insurances |
| name | VARCHAR(255) | × | |
| amount | INT | ○ | |
| unit | VARCHAR(255) | ○ | 自由に書ける文字（コードにしない：2-1） |
| note | VARCHAR(255) | ○ | |
| sort_order | INT | × | |

**T-15 insurance_pdfs（保険の書類）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| insurance_id | BIGINT | × | 外部キー → insurances |

- ファイルそのものは Active Storage がつなぐ（2-2）

**T-16 notification_logs（通知の送信履歴）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| insurance_id | BIGINT | × | 外部キー → insurances |
| notify_type | VARCHAR(20) | × | `renewal` / `maturity` |
| target_date | DATE | × | |
| days_before | INT | × | 30 または 7 |
| sent_at | DATETIME | × | |
| result | VARCHAR(20) | × | `success` / `failure` |

### 4-2. ローン

**T-17 loans（ローン）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| member_id | BIGINT | × | 外部キー → members |
| account_id | BIGINT | × | 外部キー → accounts |
| label | VARCHAR(255) | × | |
| loan_type | VARCHAR(20) | × | `housing` / `car` / `other` |
| lender | VARCHAR(255) | × | |
| original_principal | INT | × | |
| final_month | DATE | × | |
| base_month | DATE | × | |
| base_balance | INT | × | |
| base_bonus_balance | INT | × | 最初は 0 |
| repayment_method | VARCHAR(20) | × | `equal_payment` / `equal_principal` |
| rate_type | VARCHAR(20) | × | `fixed` / `variable` |
| five_year_rule | BOOLEAN | × | 最初は false |
| next_review_month | DATE | ○ | 次に返済額を見直す月。5年ルールありのときだけ入れる（D-6 4-5） |
| pay_day | INT | × | 1〜31 |
| bonus_month_1 | INT | ○ | 1〜12 |
| bonus_month_2 | INT | ○ | 1〜12 |
| is_active | BOOLEAN | × | 最初は true |

**T-18 loan_rates（金利の変更履歴）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| loan_id | BIGINT | × | 外部キー → loans |
| start_month | DATE | × | |
| rate | DECIMAL(6,3) | × | |

- 一意制約：loan_id ＋ start_month（同じローンの同じ月に、金利は1つだけ）

**T-19 loan_overrides（返済額の上書き）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| loan_id | BIGINT | × | 外部キー → loans |
| start_month | DATE | × | |
| monthly_amount | INT | × | |
| bonus_amount | INT | ○ | |

- 一意制約：loan_id ＋ start_month（同じローンの同じ月に、上書きは1つだけ）

**T-20 loan_prepayments（実際の繰上返済）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| loan_id | BIGINT | × | 外部キー → loans |
| paid_month | DATE | × | |
| amount | INT | × | |
| prepay_type | VARCHAR(20) | × | `shorten` / `reduce` |
| target | VARCHAR(20) | × | `monthly` / `bonus` |
| memo | TEXT | ○ | |

- 一意制約はなし。同じ月に「毎月分」と「ボーナス分」の両方を繰上返済することもあるため

### 4-3. ログイン

**T-21 login_locks（ログインのロック）**

| 項目 | 型 | 空 | 備考 |
|---|---|---|---|
| failed_count | INT | × | 最初は 0 |
| locked_until | DATETIME | ○ | |

### 4-4. 親を消すときに一緒に消すもの

アプリが消す（1-3）。

| 親 | 一緒に消すもの |
|---|---|
| 保険 | 保障内容、PDF（ファイルも）、通知の送信履歴、ひもづく固定費 |
| ローン | 金利の変更履歴、返済額の上書き、実際の繰上返済、ひもづく固定費 |

- 固定費が消えると、記録された収支の recurring_id は自動で空になる（3-2 T-07）

### 4-5. データベースでは守らず、アプリで確かめる決まり（3-4 の続き）

| 決まり | データベースで守らない理由 |
|---|---|
| 保険は、一括払い済み以外なら、口座かカードのどちらか一方を入れる | 収支と同じく、2つの項目にまたがる決まりのため |
| 同じお知らせ（同じ保険・種類・対象の日付・何日前）で「成功」したものは2回送らない | 「失敗」したものは送り直したいので、一意制約にできないため |

**本番のアプリを作るときに足した決まり**

テーブル定義の説明から、ありえない値を止めるために足した。どれもアプリ（モデル）で確かめる。

| テーブル | 決まり |
|---|---|
| 共通 | 年月の項目は、どの日を渡されてもその月の1日に直して保存する（1-2） |
| T-09 予算・T-10 固定費 | 支出の費目だけ選べる |
| T-09 予算 | 予算額は0以上 |
| T-10 固定費 | 支払い日は1〜31、周期は1以上、終了月は開始月以降。何も入れなければ「登録した日まで記録済み」 |
| T-13 保険 | 口座から払うときは引き落とし日が必須。保険料・払い込みの周期は0以上 |
| T-15 保険の書類 | PDF だけ、10MB まで（NF-22）。PDF かどうかは、Rails がファイル名と中身から判断した種類で確かめる |
| T-17 ローン | カーローンは返済方法が元利均等だけで、5年ルールは使えない。5年ルールは変動金利・元利均等のときだけ使え、使うときは「次に返済額を見直す月」が必須。最終返済月は計算の起点の月以降。ボーナス返済月は1〜12。借入額・残高は0以上 |
| T-18 金利 | 0以上100未満 |
| T-19 返済額の上書き | 金額は0以上 |
| T-20 繰上返済 | 金額は1円以上 |

- T-04 の月末残高・T-07 の収支の金額は、マイナスも入れられる（口座の貸越、返金）

### 4-6. 最初に入れておくデータ

Rails の最初のデータを入れる仕組み（seeds）で入れる。

| テーブル | 入れるもの |
|---|---|
| T-01 members | 夫、妻 |
| T-05 categories | 支出20個・収入4個（要件定義書 ③-5 のとおり） |
| T-12 insurance_types | 11個（要件定義書 ③-5 のとおり） |
| T-21 login_locks | 1行（failed_count は 0） |

- `bin/rails db:prepare` でデータベースを初めて作ったときに、自動で入る
- テーブルが空のときだけ入れる。「同じ名前がなければ作る」にすると、利用者が名前を変えたり消したりした費目などが、もう一度実行したときに復活してしまうため

## 用語の説明

| 用語 | 説明 |
|---|---|
| 型 | その項目に入れられるデータの種類（整数・文字・日付など） |
| 制約 | 「空を許さない」「同じものを2つ入れない」など、データベースに守らせる決まり |
| インデックス | 本の索引のようなもの。探す速さを上げる |
| 外部キー | ほかのテーブルの番号を指す項目。指す先が本当にあるかを、データベースが確かめる |
| NOT NULL | 空（null）を許さない設定 |
| UTC | 世界の標準時。日本時間より9時間遅い |
| 一意制約 | 同じ値（組み合わせ）を2つ入れさせない決まり |
| 予約語 | MySQL が自分で使うために取ってある言葉。項目名に使うと書き間違いの原因になる |
| ON DELETE SET NULL | 指している先が消えたら、指している項目を自動で空にする設定 |
| seeds | アプリを使い始めるときに、最初のデータをまとめて入れる Rails の仕組み |

## 改訂履歴

| 日付 | 内容 | 理由 |
|---|---|---|
| 2026-11-30 | 新規作成（1. 共通のルール） | D-5 の1回目で決まったため |
| 2026-11-30 | 2. コードの一覧、T-15 の見直し、T-21 の追加、Rails が自動で作るテーブルを追加 | D-5 の2回目で決まったため |
| 2026-11-30 | 3. 名義・口座・家計簿のテーブル（T-01〜T-11）を追加。T-04 の year_month を balance_month に変えた | D-5 の3回目で決まったため |
| 2026-11-30 | 4. 保険・ローン・ログインのテーブル（T-12〜T-21）、一緒に消すもの、最初に入れておくデータを追加し、D-5 を完成 | D-5 の4回目で決まったため |
| 2026-11-30 | T-10 に recorded_through（どの日まで記録したか）を追加 | D-6 で、利用者が消した収支を作り直さないために必要になったため |
| 2026-11-30 | T-17 に next_review_month（次に返済額を見直す月）を追加 | D-6 で、5年ごとの見直しの月が分からないと計算できないと分かったため |
| 2026-12-02 | T-13 に pay_day（引き落とし日）を追加 | 画面モックで、口座から払う保険を固定費に登録するときの支払い日がないと分かったため |
| 2026-12-03 | 2-4 に solid_queue_ のテーブルを家計簿と同じデータベースに置くこと、4-5 に本番のアプリを作るときに足した決まり、4-6 に最初のデータの入れ方を追記 | 本番のアプリの段階2（Issue #11）でテーブルを作ったときに決めたため |
| 2026-12-05 | 2-2 に、PDF の中身の確かめ方・開くときの住所・消すときの扱いを追記 | 本番のアプリの段階9（Issue #27）で PDF の API を作るときに決めたため |
| 2026-12-08 | 4 の T-17 の入力チェックに、カーローンは元利均等だけ・5年ルールなしを追加 | 5年ルールは住宅ローンの決まりで、マイカーローンは元利均等のため（Issue #56） |
