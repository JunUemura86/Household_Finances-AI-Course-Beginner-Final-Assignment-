# ローンの返済予定表の計算（F-26〜F-29・F-34、D-6 4）
#
# 計算する部品はこれ1つだけで、次のすべての場所で使う（場所によって金額がずれないように：D-6 4-1）
# - ローンの詳細（API-52）・一覧（API-51）・ホーム（API-17）
# - 固定費の自動記録（D-6 2-1）
# - 繰上返済の試算（API-65。extra_prepayments に「仮の繰上返済」を渡す）
#
# 返済予定表は保存せず、ローン（T-17）と金利（T-18）・上書き（T-19）・繰上返済（T-20）から毎回計算する。
# 毎月分とボーナス分は、別々の残高として計算する（D-6 4-2）。
#
# 金利の計算は、分数（Rational）で行う。小数にすると「÷12」の時点で 0.08333… と丸められ、
# 切り捨てたときに1円少なくなることがあるため（例：3,000万円 × 1% ÷ 12 が 24,999円になる）。
# 分数は途中で丸めないので、1円未満を切り捨てるのは最後の1回だけになる
class LoanScheduleCalculator
  # 返済予定表の1行（金額は毎月分とボーナス分を合わせたもの：D-4 4-7）
  # interest は、その月に払った利息（持ち越していた未払利息を払った分も含む）。
  # unpaid_interest は、払いきれずに持ち越した未払利息の残り（D-6 4-5）
  Row = Struct.new(:month, :rate, :payment, :principal, :interest, :unpaid_interest, :balance,
                   :monthly_payment, :bonus_payment, :is_bonus_month, :is_overridden, keyword_init: true)

  # 試算用の「仮の繰上返済」（T-20 の行と同じ名前で値を持つ）
  Prepayment = Struct.new(:paid_month, :amount, :prepay_type, :target, keyword_init: true)

  # 5年ルール：返済額を見直す間隔（月）と、上がるときの上限（前の返済額の1.25倍）（D-6 4-5）
  REVIEW_INTERVAL_MONTHS = 60
  REVIEW_CAP = Rational(5, 4)

  attr_reader :loan

  def initialize(loan, extra_prepayments: [])
    @loan = loan
    @rates = loan.loan_rates.sort_by(&:start_month).map { |r| [ r.start_month, r.rate.to_r ] }
    raise ArgumentError, "金利が1つもないので計算できません" if @rates.empty?

    @overrides = loan.loan_overrides.index_by(&:start_month)
    @prepayments = (loan.loan_prepayments.to_a + extra_prepayments).group_by { |p| p.paid_month.beginning_of_month }
  end

  # 返済予定表（起点の次の月から完済まで。返済のある月だけ）
  def schedule
    @schedule ||= build
  end

  # 完済の月（返済予定表の最後の月）
  def payoff_month
    schedule.last&.month
  end

  # 完済までに払う利息の合計
  def total_interest
    schedule.sum(&:interest)
  end

  def row_for(month)
    month = month.beginning_of_month
    schedule.find { |row| row.month == month }
  end

  # その月の返済（と繰上返済）が終わったあとの残高。起点の月以前なら起点の残高、完済後なら 0
  def balance_after(month)
    month = month.beginning_of_month
    return loan.base_balance + loan.base_bonus_balance if month <= loan.base_month

    schedule.reverse.find { |row| row.month <= month }&.balance || 0
  end

  # その月に使う金利（年利％）。その月より前で、いちばん新しい変更。すべて先の月なら最初の金利
  def rate_at(month)
    (@rates.reverse.find { |start, _| start <= month } || @rates.first).last
  end

  # 5年ルール・125%ルールを使うか（変動金利・元利均等で「あり」のときだけ：D-6 4-5）
  def five_year_rule?
    loan.five_year_rule && loan.variable? && loan.equal_payment?
  end

  def override_at(month)
    @overrides[month]
  end

  def prepayments_at(month, kind)
    Array(@prepayments[month]).select { |p| p.target.to_s == kind.to_s }
  end

  private

  def build
    portions = [ Portion.new(self, :monthly, loan.base_balance, loan.final_month) ]
    bonus_months = [ loan.bonus_month_1, loan.bonus_month_2 ].compact.uniq.sort
    if bonus_months.any? && loan.base_bonus_balance.to_i.positive?
      portions << Portion.new(self, :bonus, loan.base_bonus_balance, loan.final_month, bonus_months:)
    end

    rows = []
    month = loan.base_month.next_month
    while portions.any?(&:active?) && month <= loan.final_month
      rate = rate_at(month)
      paid = portions.to_h { |portion| [ portion.kind, portion.step(month, rate) ] }
      rows << to_row(month, rate, paid, portions) if paid.values.any?
      month = month.next_month
    end
    rows
  end

  def to_row(month, rate, paid, portions)
    results = paid.values.compact
    Row.new(month:, rate: rate.to_f, payment: results.sum { |r| r[:payment] },
            principal: results.sum { |r| r[:principal] }, interest: results.sum { |r| r[:interest] },
            unpaid_interest: portions.sum(&:unpaid), balance: portions.sum(&:balance),
            monthly_payment: paid[:monthly]&.fetch(:payment) || 0, bonus_payment: paid[:bonus]&.fetch(:payment) || 0,
            is_bonus_month: !paid[:bonus].nil?, is_overridden: results.any? { |r| r[:overridden] })
  end

  # 毎月分・ボーナス分の、それぞれの計算（残高・返済額・未払利息・最終返済月を持つ）
  class Portion
    attr_reader :kind, :balance, :unpaid

    def initialize(calculator, kind, balance, final_month, bonus_months: nil)
      @calc = calculator
      @kind = kind
      @balance = balance.to_i
      @unpaid = 0
      @bonus_months = bonus_months
      # 最終返済月（期間短縮型の繰上返済で早まる）。ボーナス分は、最終返済月までの最後のボーナス月
      @final = last_period_on_or_before(final_month)
      # 返済の間隔（月）。毎月分は1、ボーナス分は年2回なら6・年1回なら12
      @interval = bonus? ? 12 / bonus_months.size : 1
      # 返済額を計算し直すときの、1回あたりの利率にするための割合
      @rate_factor = Rational(@interval, 12)
      @payment = nil          # 返済額（元利均等・上書き）
      @principal_amount = nil # 毎回の元金（元金均等）
      @overridden = false
      @needs_recalc = true    # 最初の回と、返済額軽減型の繰上返済のあとは計算し直す
      @last_rate = nil
      @next_review = calculator.loan.next_review_month if calculator.five_year_rule?
    end

    def active?
      @balance.positive? || @unpaid.positive?
    end

    # その月の1回分を払う。払う月でなければ nil
    def step(month, annual_rate)
      return nil unless active? && period?(month)

      rate = annual_rate / 100 * @rate_factor
      remaining = periods_between(month, @final)
      update_payment(month, annual_rate, rate, remaining)
      result = pay(interest_rate(month, rate), remaining)
      apply_prepayments(month, rate)
      result.merge(overridden: @overridden)
    end

    private

    def bonus?
      @kind == :bonus
    end

    # 利息の計算に使う利率。ボーナス分は、前回のボーナス返済の次の月から今回までの各月の金利を、
    # 1か月ずつ足したもの（銀行の計算に合わせる。途中で金利が変わると、その月から新しい金利になる）
    # 例：1月・7月払いで、8〜12月が 1.125%、1月が 1.375% なら（1.125×5 ＋ 1.375×1）÷ 1200
    def interest_rate(month, rate)
      return rate unless bonus?

      (0...@interval).sum { |back| @calc.rate_at(month.advance(months: -back)) } / 100 / 12
    end

    def period?(month)
      bonus? ? @bonus_months.include?(month.month) : true
    end

    # from から to までに、払う月が何回あるか（両端を含む）
    def periods_between(from, to)
      return 0 if from > to
      return (to.year * 12 + to.month) - (from.year * 12 + from.month) + 1 unless bonus?

      count = 0
      month = from
      while month <= to
        count += 1 if period?(month)
        month = month.next_month
      end
      count
    end

    def last_period_on_or_before(month)
      month = month.prev_month until period?(month)
      month
    end

    # month の次から数えて n 回目の、払う月
    def nth_period_after(month, n)
      n.times do
        month = month.next_month
        month = month.next_month until period?(month)
      end
      month
    end

    # 返済額が決まり直すきっかけ（D-6 4-4）。同じ月に重なったら、上書きを勝たせる
    def update_payment(month, annual_rate, rate, remaining)
      rate_changed = !@last_rate.nil? && annual_rate != @last_rate
      @last_rate = annual_rate

      if review_month?(month)
        # 5年ごとの見直し：計算し直す。ただし前の返済額の1.25倍まで（D-6 4-5）
        previous = @payment
        recalculate(rate, remaining)
        @payment = [ @payment, (previous * REVIEW_CAP).floor ].min if previous
      elsif @needs_recalc || (rate_changed && !@calc.five_year_rule?)
        # 5年ルールがあるときは、金利が変わっても返済額を変えない（元金と利息の割合だけが変わる）
        recalculate(rate, remaining)
      end
      @needs_recalc = false

      apply_override(month)
    end

    def review_month?(month)
      return false unless @next_review && month >= @next_review

      @next_review = @next_review.advance(months: REVIEW_INTERVAL_MONTHS) while @next_review <= month
      true
    end

    # 返済額（元利均等）か、毎回の元金（元金均等）を計算し直す。1円未満は切り捨て（D-6 4-3）
    def recalculate(rate, remaining)
      @overridden = false
      remaining = [ remaining, 1 ].max
      if @calc.loan.equal_principal?
        @payment = nil
        @principal_amount = @balance / remaining
      elsif rate.zero?
        @payment = @balance / remaining
      else
        factor = (1 + rate)**remaining
        @payment = (@balance * rate * factor / (factor - 1)).floor
      end
    end

    # 返済額の上書き（T-19）。ボーナス分は、ボーナス月の加算額が入っているときだけ
    def apply_override(month)
      override = @calc.override_at(month)
      amount = override && (bonus? ? override.bonus_amount : override.monthly_amount)
      return if amount.nil?

      @payment = amount
      @principal_amount = nil
      @overridden = true
    end

    # 1回分を払う。利息は1円未満を切り捨て。最終回は残りを全部払う（D-6 4-3）
    # 利息が返済額を超えたら、払いきれない分を未払利息として持ち越し、次から先に払う（D-6 4-5）
    def pay(rate, remaining)
      due = (@balance * rate).floor + @unpaid

      if remaining <= 1
        principal = @balance
        interest = due
      elsif @principal_amount
        principal = [ @principal_amount, @balance ].min
        interest = due
      elsif @payment >= due
        interest = due
        principal = [ @payment - due, @balance ].min
      else
        interest = @payment
        principal = 0
      end

      @unpaid = due - interest
      @balance -= principal
      { payment: principal + interest, principal:, interest: }
    end

    # 実際の繰上返済（と試算の仮の繰上返済）。その月のふつうの返済が終わったあとに残高から引く（D-6 4-6）
    def apply_prepayments(month, rate)
      @calc.prepayments_at(month, @kind).each do |prepayment|
        @balance -= [ prepayment.amount.to_i, @balance ].min
        next unless @balance.positive?

        if prepayment.prepay_type.to_s == "reduce"
          @needs_recalc = true # 返済額軽減型：減った残高で計算し直す
        else
          shorten(month, rate) # 期間短縮型：返済額は変えず、早く終わる
        end
      end
    end

    # 期間短縮型：今の返済額のまま払うと、いつ終わるかを計算し、それを新しい最終返済月として覚える。
    # このあとに見直しや金利の変更で計算し直すときも、早まった最終返済月を使う（D-8 2-1）
    def shorten(month, rate)
      count =
        if @principal_amount
          (@balance.to_f / @principal_amount).ceil
        elsif rate.zero?
          (@balance.to_f / @payment).ceil
        else
          interest_only = (@balance * rate).to_f
          return if @payment <= interest_only # 今の返済額では利息しか払えないので、早まらない

          (Math.log(@payment / (@payment - interest_only)) / Math.log(1 + rate.to_f)).ceil
        end
      @final = [ nth_period_after(month, count), @final ].min
    end
  end
end
