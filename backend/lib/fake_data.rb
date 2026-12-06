# 速さの確認（MC-16、NF-04〜06）のための、作り物のデータ（D-8 1-5）
# 10年分（120か月）× 1か月あたり約250件 ＝ 収支 約3万件と、口座・カード・月末残高・予算を入れる
# 名前・金額はすべて作り物。速く入れるため、まとめて入れる（insert_all）
class FakeData
  MONTHS = 120
  PER_MONTH = 250
  SHOPS = %w[〇〇スーパー △△ドラッグ □□書店 ◇◇食堂 ☆☆コーヒー 〇〇電器 △△ホームセンター □□ベーカリー
             ◇◇ガソリン ☆☆クリーニング 〇〇薬局 △△精肉店 □□鮮魚店 ◇◇八百屋 ☆☆文具].freeze

  def insert
    now = Time.current
    member = Member.order(:id).first
    accounts = 2.times.map { |i| Account.create!(member:, bank_name: "作り物の銀行#{i + 1}", label: "速さの確認用") }
    card = Card.create!(member:, company: "rakuten", label: "速さの確認用のカード", debit_account: accounts.first)
    expense_ids = Category.active.expense.pluck(:id)
    income_id = Category.active.income.pick(:id)
    first_month = Date.current.beginning_of_month.advance(months: -(MONTHS - 1))

    MONTHS.times do |i|
      month = first_month.advance(months: i)
      insert_month(month, accounts, card, expense_ids, income_id, now)
      Balance.insert_all(accounts.map { |a| { account_id: a.id, balance_month: month, amount: rand(100_000..3_000_000), created_at: now, updated_at: now } })
    end
    expense_ids.first(5).each { |id| Budget.find_or_create_by!(category_id: id, target_month: nil) { |b| b.amount = 50_000 } }
    puts "作り物のデータを入れました：収支 #{Transaction.where(account: accounts).or(Transaction.where(card:)).count}件"
  end

  private

  def insert_month(month, accounts, card, expense_ids, income_id, now)
    rows = Array.new(PER_MONTH) do |n|
      income = n.zero?
      by_card = !income && n.odd?
      { date: month.change(day: rand(1..month.end_of_month.day)), kind: income ? "income" : "expense",
        amount: income ? 300_000 : rand(100..20_000), payee: income ? "作り物の給与" : SHOPS.sample,
        account_id: by_card ? nil : accounts.sample.id, card_id: by_card ? card.id : nil, memo: "",
        source: by_card ? "csv" : "manual", created_at: now, updated_at: now }
    end
    # MySQL はまとめて入れた行の番号を返さないので、その月・その時刻に作った行を、番号の順に読み直す
    Transaction.insert_all(rows)
    ids = Transaction.where(date: month..month.end_of_month, created_at: now).order(:id).pluck(:id)
    raise "作り物の収支の数が合いません（#{ids.size}／#{rows.size}）" if ids.size != rows.size
    items = ids.zip(rows).map do |id, row|
      { transaction_id: id, category_id: row[:kind] == "income" ? income_id : expense_ids.sample, amount: nil,
        sort_order: 1, created_at: now, updated_at: now }
    end
    TransactionItem.insert_all(items)
  end
end
