# 見せるための作り物のデータ（README の画面イメージ・操作動画、AWS に載せるときのダミーデータ）
#
# - 銀行・保険会社・お店の名前は、すべて「〇〇銀行」のような架空のもの。金額も作り物
# - 今日の日付を基準に、収支は12か月分（11か月前から今月の今日まで）、月末残高は先月までの12か月分を作る
# - 保険・ローン・固定費は、ふつうの保存の仕組み（モデル）を通して作る。
#   固定費・ローンの返済額などが、本物と同じ計算で入るようにするため
# - 名義・費目・保険の種類は、最初のデータ（db/seeds.rb）のものを名前で探して使う
# - 毎回同じデータになるよう、乱数の種を決めておく
class DemoData
  SEED = 20_261_206
  MONTHS = 12

  # 口座払い・カード払いの、よく使うお店（お店の名前 → 費目の名前、金額の幅）
  SHOPS = [
    [ "〇〇スーパー", "食費", 2_000..7_000 ],
    [ "□□ベーカリー", "食費", 600..1_500 ],
    [ "△△ドラッグ", "日用品", 800..3_500 ],
    [ "◇◇食堂", "外食", 1_800..4_500 ],
    [ "☆☆コーヒー", "外食", 500..1_200 ],
    [ "〇〇ガソリン", "車両費", 4_000..6_500 ],
    [ "△△書店", "趣味・娯楽", 1_000..3_000 ],
    [ "□□服店", "衣服・美容", 3_000..8_000 ]
  ].freeze

  def initialize
    @random = Random.new(SEED)
    @today = Date.current
    @this_month = @today.beginning_of_month
    @first_month = @this_month.advance(months: -(MONTHS - 1))
  end

  def insert
    ActiveRecord::Base.transaction do
      prepare_masters
      insert_accounts_and_cards
      insert_balances
      insert_rules_and_budgets
      insert_insurances
      insert_loans
      insert_recurrings
      insert_transactions
      # 固定費（保険・ローンから作られたものも含む）を、最初の月の1日から今日まで記録する
      Recurring.update_all(recorded_through: @first_month - 1)
      RecurringRecorder.run(today: @today)
    end
    puts "作り物のデータを入れました：収支 #{Transaction.count}件・保険 #{Insurance.count}件・ローン #{Loan.count}件"
  end

  private

  def prepare_masters
    @husband, @wife = Member.order(:sort_order).first(2)
    raise "名義（夫・妻）がありません。先に bin/rails db:seed を動かしてください" unless @wife

    @categories = Category.active.index_by(&:name)
  end

  def category(name)
    @categories.fetch(name) { raise "費目「#{name}」がありません（db/seeds.rb の費目の名前を変えていませんか）" }
  end

  def insert_accounts_and_cards
    @salary_h = Account.create!(member: @husband, bank_name: "〇〇銀行", label: "給与口座")
    @living = Account.create!(member: @husband, bank_name: "〇〇銀行", label: "生活費口座")
    @salary_w = Account.create!(member: @wife, bank_name: "△△銀行", label: "給与口座")
    @card_h = Card.create!(member: @husband, company: "rakuten", label: "夫の楽天カード", debit_account: @salary_h)
    @card_w = Card.create!(member: @wife, company: "rakuten", label: "妻の楽天カード", debit_account: @salary_w)
  end

  # 月末残高（先月までの12か月分）。少しずつ増えるようにし、ボーナスの月は大きく増やす
  def insert_balances
    { @salary_h => 820_000, @living => 310_000, @salary_w => 640_000 }.each do |account, start|
      amount = start
      12.downto(1) do |back|
        month = @this_month.advance(months: -back)
        amount += [ 6, 12 ].include?(month.month) ? 180_000 : @random.rand(-20_000..45_000)
        Balance.create!(account:, balance_month: month, amount:)
      end
    end
  end

  def insert_rules_and_budgets
    SHOPS.first(5).each { |shop, name, _| CategoryRule.create!(keyword: shop, category: category(name)) }
    # 使った割合が 80% 未満・80〜100%・100% 超えが混ざるように、今月の支出と合わせて決めている
    { "食費" => 60_000, "外食" => 15_000, "日用品" => 12_000, "車両費" => 15_000, "趣味・娯楽" => 10_000,
      "衣服・美容" => 10_000 }.each do |name, amount|
      Budget.create!(category: category(name), target_month: nil, amount:)
    end
  end

  def insert_insurances
    medical = Insurance.create!(
      insurance_type: InsuranceType.find_by!(name: "医療保険"), company: "〇〇生命", product_name: "〇〇医療保険",
      contractor_member_id: @husband.id, insured_name: "夫", beneficiary_name: "夫",
      purpose: "夫が入院・手術したときの医療費と、働けない間の収入の減少に備える", coverage_period: "終身",
      start_date: Date.new(@today.year - 6, 4, 1), renewal_date: @today + 12, premium: 4_800,
      premium_cycle_months: 1, payment_account: @living, pay_day: 27
    )
    medical.insurance_coverages.create!(name: "入院給付金", amount: 5_000, unit: "1日あたり", note: "60日まで", sort_order: 1)
    medical.insurance_coverages.create!(name: "手術給付金", amount: 50_000, unit: "1回あたり", sort_order: 2)

    education = Insurance.create!(
      insurance_type: InsuranceType.find_by!(name: "学資保険"), company: "△△生命", product_name: "△△こども保険",
      contractor_member_id: @wife.id, insured_name: "長男", beneficiary_name: "妻",
      purpose: "長男の大学の入学金・授業料に備える", coverage_period: "長男が18歳になるまで",
      start_date: Date.new(@today.year - 3, 4, 1), maturity_date: Date.new(@today.year + 12, 3, 1),
      premium: 120_000, premium_cycle_months: 12, payment_card: @card_w
    )
    education.insurance_coverages.create!(name: "満期学資金", amount: 2_000_000, unit: "満期のとき", sort_order: 1)

    car = Insurance.create!(
      insurance_type: InsuranceType.find_by!(name: "自動車保険"), company: "□□損保", product_name: "□□自動車保険",
      contractor_member_id: @husband.id, insured_name: "夫", purpose: "車の事故で、相手や自分の車・けがを補償する",
      coverage_period: "1年（毎年更新）", start_date: Date.new(@today.year - 2, 7, 10),
      renewal_date: (@today + 200).change(day: 10), premium: 48_000, premium_cycle_months: 12,
      payment_account: @salary_h, pay_day: 10
    )
    car.insurance_coverages.create!(name: "対人賠償", unit: "無制限", sort_order: 1)
    car.insurance_coverages.create!(name: "車両保険", amount: 1_500_000, sort_order: 2)
  end

  def insert_loans
    base = @this_month.advance(months: -30)
    house_h = Loan.create!(
      member: @husband, account: @living, label: "住宅ローン（夫）", loan_type: "housing", lender: "〇〇銀行",
      original_principal: 30_000_000, base_month: base, base_balance: 28_600_000,
      final_month: base.advance(years: 32), repayment_method: "equal_payment", rate_type: "variable",
      five_year_rule: true, next_review_month: base.advance(years: 5), pay_day: 27, initial_rate: 0.475
    )
    house_h.loan_rates.create!(start_month: @this_month.advance(months: -6), rate: 0.625)
    house_h.loan_prepayments.create!(paid_month: @this_month.advance(months: -10), amount: 1_000_000,
                                     prepay_type: "shorten", target: "monthly", memo: "ボーナスから")

    Loan.create!(
      member: @wife, account: @salary_w, label: "住宅ローン（妻）", loan_type: "housing", lender: "〇〇銀行",
      original_principal: 20_000_000, base_month: base, base_balance: 19_100_000,
      final_month: base.advance(years: 32), repayment_method: "equal_payment", rate_type: "variable",
      five_year_rule: true, next_review_month: base.advance(years: 5), pay_day: 27, initial_rate: 0.475
    )

    car_base = @this_month.advance(months: -14)
    Loan.create!(
      member: @husband, account: @salary_h, label: "マイカーローン", loan_type: "car", lender: "△△クレジット",
      original_principal: 2_400_000, base_month: car_base, base_balance: 2_050_000,
      final_month: car_base.advance(years: 5), repayment_method: "equal_payment", rate_type: "fixed",
      pay_day: 27, initial_rate: 1.9
    )
  end

  # 口座から引き落とされる固定費（保険・ローンからのものは、保存したときに自動で作られている）
  def insert_recurrings
    [
      [ "電気代（〇〇電力）", 9_800, "水道光熱費", 1, 26 ],
      [ "スマホ代（△△モバイル）", 6_400, "通信費", 1, 25 ],
      [ "水道代", 5_600, "水道光熱費", 2, 20 ]
    ].each do |name, amount, category_name, cycle_months, pay_day|
      Recurring.create!(name:, amount:, category: category(category_name), account: @living, cycle_months:,
                        pay_day:, start_month: @this_month.advance(years: -1))
    end
  end

  def insert_transactions
    MONTHS.times do |i|
      month = @first_month.advance(months: i)
      last_day = month == @this_month ? @today.day : month.end_of_month.day
      insert_salaries(month, last_day)
      insert_shopping(month, last_day)
    end
    # 1件を2つの費目に分けた収支（食費と日用品）
    split = Transaction.new(date: @today, kind: "expense", amount: 8_200, payee: "〇〇スーパー", account: @living,
                            source: "manual", memo: "日用品もまとめて")
    split.assign_items([ { category_id: category("食費").id }, { category_id: category("日用品").id, amount: 2_200 } ])
    split.save!
    top_up_this_month
  end

  # 今月の予算の色の違い（80% を超えると黄色、100% を超えると赤）が見えるよう、
  # 食費は予算の約87%、外食は約110%になるまで、今月の買い物を足す（月の初めでも同じに見えるように）
  def top_up_this_month
    { "食費" => [ 52_000, "〇〇スーパー" ], "外食" => [ 16_400, "◇◇食堂" ] }.each do |name, (target, shop)|
      scope = Transaction.where(date: @this_month..@today).expense
      spent = Transaction.spent_by_category(scope)[category(name).id].to_i
      while spent < target
        amount = [ @random.rand(3_000..6_000).round(-1), target - spent ].min
        record(@this_month.change(day: @random.rand(1..@today.day)), "expense", amount, shop, name, card: @card_h,
               source: "csv", csv_import: @card_h.csv_imports.find_by!(file_name: "enavi#{@this_month.strftime('%Y%m')}.csv"))
        spent += amount
      end
    end
  end

  # 給与は25日。今月の25日がまだ来ていなければ、今日の日付で入れる（ホームの収入が0円にならないように）
  # 賞与は6月・12月の10日（今月の10日がまだ来ていなければ入れない）
  def insert_salaries(month, last_day)
    day = [ 25, last_day ].min
    { @salary_h => 320_000, @salary_w => 210_000 }.each do |account, amount|
      record(month.change(day:), "income", amount, "給与（〇〇株式会社）", "給与", account:)
    end
    return unless [ 6, 12 ].include?(month.month) && last_day >= 10

    { @salary_h => 450_000, @salary_w => 300_000 }.each do |account, amount|
      record(month.change(day: 10), "income", amount, "賞与（〇〇株式会社）", "賞与", account:)
    end
  end

  # 買い物：口座払いは手で入れたもの、カード払いは CSV から取り込んだもの
  def insert_shopping(month, last_day)
    imports = [ @card_h, @card_w ].index_with do |card|
      CsvImport.create!(card:, file_name: "enavi#{month.strftime('%Y%m')}.csv", imported_at: month.end_of_month,
                        row_count: 0, skipped_count: 0)
    end
    count = month == @this_month ? [ last_day * 2, 12 ].max : 26
    count.times do
      shop, name, range = SHOPS.sample(random: @random)
      date = month.change(day: @random.rand(1..last_day))
      amount = @random.rand(range).round(-1)
      if @random.rand < 0.6
        card = [ @card_h, @card_w ].sample(random: @random)
        record(date, "expense", amount, shop, name, card:, source: "csv", csv_import: imports[card])
      else
        record(date, "expense", amount, shop, name, account: [ @living, @salary_w ].sample(random: @random))
      end
    end
    imports.each_value { |import| import.update!(row_count: import.transactions.count) }
  end

  def record(date, kind, amount, payee, category_name, source: "manual", **payment)
    transaction = Transaction.new(date:, kind:, amount:, payee:, source:, memo: "", **payment)
    transaction.assign_items([ { category_id: category(category_name).id } ])
    transaction.save!
  end
end
