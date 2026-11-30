# ③-4 ER図

アプリで扱う「もの」（エンティティ）と、そのつながりを表した図です。
それぞれの項目（列）の中身は [07_tables.md](07_tables.md)（③-5 テーブル定義）に書いています。

## ER図

```mermaid
erDiagram
    MEMBER ||--o{ ACCOUNT : "持つ"
    MEMBER ||--o{ CARD : "持つ"
    MEMBER ||--o{ INSURANCE : "契約者"
    MEMBER ||--o{ LOAN : "名義人"
    ACCOUNT ||--o{ CARD : "引き落とし先"
    ACCOUNT ||--o{ BALANCE : "月末残高"
    ACCOUNT |o--o{ TRANSACTION : "入出金"
    CARD |o--o{ TRANSACTION : "カード払い"
    CARD ||--o{ CSV_IMPORT : "取り込み"
    CSV_IMPORT |o--o{ TRANSACTION : "取り込んだ明細"
    TRANSACTION ||--|{ TRANSACTION_ITEM : "費目の内訳"
    CATEGORY ||--o{ TRANSACTION_ITEM : "費目"
    CATEGORY ||--o{ CATEGORY_RULE : "振り分け先"
    CATEGORY ||--o{ BUDGET : "予算"
    CATEGORY ||--o{ RECURRING : "費目"
    ACCOUNT |o--o{ RECURRING : "引き落とし口座"
    RECURRING |o--o{ TRANSACTION : "自動記録"
    INSURANCE_TYPE ||--o{ INSURANCE : "種類"
    ACCOUNT |o--o{ INSURANCE : "支払い口座"
    CARD |o--o{ INSURANCE : "支払いカード"
    INSURANCE ||--o{ INSURANCE_COVERAGE : "保障内容"
    INSURANCE ||--o{ INSURANCE_PDF : "書類"
    INSURANCE ||--o{ NOTIFICATION_LOG : "送ったお知らせ"
    INSURANCE |o--o| RECURRING : "保険料"
    ACCOUNT ||--o{ LOAN : "返済口座"
    LOAN ||--o{ LOAN_RATE : "金利の変更履歴"
    LOAN ||--o{ LOAN_OVERRIDE : "返済額の上書き"
    LOAN ||--o{ LOAN_PREPAYMENT : "実際の繰上返済"
    LOAN |o--o| RECURRING : "返済額"
```

**記号の読み方**

| 記号 | 意味 | 例 |
|---|---|---|
| `\|\|--o{` | 1対多（相手は0個以上） | 1人の名義に、口座が0個以上ひもづく |
| `\|\|--\|{` | 1対多（相手は1個以上） | 1件の収支に、費目の内訳が1つ以上ひもづく |
| `\|o--o{` | 0か1対多（ひもづかないこともある） | 収支は、口座にひもづくこともあれば、ひもづかない（カード払い）こともある |
| `\|o--o\|` | 0か1対0か1 | 保険1つに、固定費が0か1つひもづく |

## エンティティ一覧

| エンティティ | 日本語名 | 説明 | 関係する機能 |
|---|---|---|---|
| MEMBER | 名義 | 夫・妻。口座・カード・保険・ローンに「どちらのものか」を持たせる | F-10, F-17 |
| ACCOUNT | 口座 | 通帳 | F-14, F-16 |
| CARD | カード | 楽天カード。引き落とし口座を1つ持つ | F-15 |
| BALANCE | 月末残高 | 口座ごと・月ごとの残高 | F-16, F-17 |
| TRANSACTION | 収支 | 1件の収入・支出。必ず口座かカードのどちらかにひもづく | F-04〜F-06, F-10, F-31, F-32 |
| TRANSACTION_ITEM | 収支の費目 | 1件の収支に付ける費目（1つ以上）。金額で分けることもできる | F-03, F-11, F-13, F-33 |
| CSV_IMPORT | 取り込み履歴 | いつ・どの CSV を取り込んだか（重複チェックや、取り込みの取り消しに使う） | F-01, F-02 |
| CATEGORY | 費目 | 食費・光熱費など。収入用・支出用がある | F-09 |
| CATEGORY_RULE | 振り分けルール | 「このお店 → この費目」 | F-03 |
| BUDGET | 予算 | 費目ごとの予算（家族全体）。対象の月が空なら毎月の金額、入っていればその月だけの金額 | F-12, F-13 |
| RECURRING | 固定費 | 口座から定期的に引き落とされる支出。保険・ローンから自動で作られることもある | F-07, F-08 |
| INSURANCE_TYPE | 保険の種類 | 生命保険・学資保険など | F-18 |
| INSURANCE | 保険 | 加入中の保険。契約者（夫／妻）を持つ。被保険者は名前を文字で持つ | F-19, F-21, F-22 |
| INSURANCE_COVERAGE | 保障内容 | 保険ごとの保障（名前と金額）。何行でも追加できる | F-19, F-21 |
| INSURANCE_PDF | 保険の書類 | 保険にひもづく PDF | F-20 |
| NOTIFICATION_LOG | 通知の送信履歴 | いつ・どの保険についてメールを送ったか（同じお知らせを何度も送らないため） | F-23 |
| LOAN | ローン | 住宅ローン・マイカーローン。名義人（夫／妻）と返済口座を持つ | F-24, F-28 |
| LOAN_RATE | 金利の変更履歴 | 「〇年〇月から〇%」 | F-25, F-26 |
| LOAN_OVERRIDE | 返済額の上書き | 「〇年〇月から返済額は〇円」 | F-27 |
| LOAN_PREPAYMENT | 実際の繰上返済 | 実際にした繰上返済の記録。残高の計算に反映する | F-26, F-34 |
| LOGIN_LOCK | ログインのロック | パスワードを続けて間違えた回数と、ロックが解ける日時。ほかのものとはつながらないので、図には描かない | F-35 |

## この章で決まったルール

- 「一人ずつ」の収支は、収支にひもづく口座・カードの名義から自動で分かるようにする（収支1件ごとに夫・妻を選ばない）
- ローンの返済予定表と繰上返済の試算結果は保存せず、表示するたびに計算する
- 住宅ローンはペアローンのため、夫の分・妻の分の2本のローンとして登録する
- 固定費として自動で記録するのは、口座から引き落とされるものだけ。カードで払っている固定費は CSV の取り込みで記録する（同じ支出を2回数えないため）

## 改訂履歴

| 日付 | 内容 | 理由 |
|---|---|---|
| 2026-11-29 | 新規作成 | － |
| 2026-11-29 | TRANSACTION_ITEM・INSURANCE_COVERAGE・LOAN_PREPAYMENT を追加し、費目は TRANSACTION_ITEM につなぐ形に変更。保険の支払い口座・カードのつながりを追加 | ③-5 で、1件の収支に複数の費目を付ける・保障内容を何行でも持つ・実際の繰上返済を記録する、と決めたため |
| 2026-11-30 | エンティティ一覧に LOGIN_LOCK を追加（図には描かない） | 設計 D-5 で、ログインのロックの回数をデータベースに覚えると決めたため |
