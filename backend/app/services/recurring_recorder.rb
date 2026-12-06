# 固定費の自動記録（F-08、D-6 2-1）
#
# 使用中の固定費ごとに、「どの日まで記録したか」（recorded_through）の次の日から今日までの支払い日を探し、
# 収支を1件ずつ記録する。何度動かしても結果は同じ（D-6 1-2）
# - 一度通り過ぎた日は二度と見ないので、利用者が消した収支は作り直さない
# - 同じ固定費・同じ日付の収支は2回作らない（データベースの一意制約と二重に守る）
class RecurringRecorder
  # 今日までの分を記録する。記録した収支の件数を返す
  def self.run(today: Date.current)
    Recurring.where(is_active: true).find_each.sum { |recurring| new(recurring, today).record }
  end

  def initialize(recurring, today)
    @recurring = recurring
    @today = today
  end

  # 1つの固定費の分を記録する。収支の記録と recorded_through を進めるのは、1つの処理としてまとめて行う
  # （途中で止まっても半端にならないように）
  def record
    count = 0
    Recurring.transaction do
      @recurring.lock! # 毎朝の処理が同時に2つ動いても、二重に記録しないように
      if @recurring.recorded_through < @today
        payment_dates(@recurring.recorded_through + 1, @today).each do |date|
          count += 1 if record_on(date)
        end
        @recurring.update!(recorded_through: @today)
      end
    end
    count
  end

  private

  # from から to までの間の支払い日。開始月から「周期」ごとの月の、支払い日（その月にない日は月末）
  def payment_dates(from, to)
    dates = []
    month = @recurring.start_month
    while month <= to
      break if @recurring.end_month && month > @recurring.end_month

      date = month.change(day: [ @recurring.pay_day, month.end_of_month.day ].min)
      dates << date if date >= from && date <= to
      month = month.advance(months: @recurring.cycle_months)
    end
    dates
  end

  # その日の収支を1件記録する。記録したら true
  def record_on(date)
    return false if Transaction.exists?(recurring_id: @recurring.id, date:)

    amount = amount_on(date)
    return false unless amount&.positive? # ローンの返済がない月（完済のあとなど）は記録しない

    transaction = Transaction.new(date:, kind: "expense", amount:, payee: @recurring.name, memo: "",
                                  account_id: @recurring.account_id, source: "recurring", recurring: @recurring)
    transaction.assign_items([ { category_id: @recurring.category_id, amount: nil } ])
    transaction.save!
    true
  end

  # 金額。ふつうの固定費・保険から作ったものは登録した金額（保険は保険料）
  # ローンから作ったものは、その月の返済予定額（ボーナス月は加算額も含む：返済予定表の payment）
  def amount_on(date)
    return @recurring.amount unless @recurring.loan_id

    @recurring.loan.calculator.row_for(date)&.payment
  end
end
