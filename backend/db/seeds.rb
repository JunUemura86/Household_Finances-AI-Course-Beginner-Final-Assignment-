# 最初に入れておくデータ（D-5 4-6、要件定義書 ③-5「最初から用意しておくデータ」）
#
# `bin/rails db:prepare` でデータベースを初めて作ったときに、自動で入る。
# 何度実行しても2重に入らないよう、テーブルが空のときだけ入れる。
# 「同じ名前がなければ作る」にしないのは、利用者が名前を変えたり消したりした費目などを、
# もう一度実行したときに復活させないため。

# T-01 名義
if Member.none?
  [ "夫", "妻" ].each.with_index(1) do |name, i|
    Member.create!(name:, sort_order: i)
  end
end

# T-05 費目（支出20個・収入4個）
if Category.none?
  expense_names = %w[
    食費 外食 日用品 住居費 住宅ローン返済 水道光熱費 通信費 保険料 車両費 カーローン返済
    交通費 医療費 教育費 子ども関連 衣服・美容 趣味・娯楽 お出かけ 交際費 税金・社会保険 その他
  ]
  income_names = %w[給与 賞与 臨時収入 その他収入]

  (expense_names.map { [ it, "expense" ] } + income_names.map { [ it, "income" ] })
    .each.with_index(1) do |(name, kind), i|
      Category.create!(name:, kind:, sort_order: i)
    end
end

# T-12 保険の種類（11個）
if InsuranceType.none?
  %w[
    生命保険（死亡保障） 医療保険 がん保険 介護保険 学資保険 個人年金保険
    収入保障保険 自動車保険 火災保険（地震保険を含む） 傷害保険 その他
  ].each.with_index(1) do |name, i|
    InsuranceType.create!(name:, sort_order: i)
  end
end

# T-21 ログインのロック（1行だけ。続けて間違えた回数は0）
LoginLock.create!(failed_count: 0) if LoginLock.none?
