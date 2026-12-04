# T-04 月末残高
class Balance < ApplicationRecord
  belongs_to :account

  # 月末残高の保存で、入力に間違いがあるとき。message はそのまま画面に出す日本語
  class InvalidInput < StandardError; end

  # 推移のグラフに並べる月の数（F-17）
  TREND_MONTHS = 12

  # 年月は、その月の1日の日付で持つ（D-5 1-2）。どの日を渡されても1日に直す
  normalizes :balance_month, with: ->(date) { date.beginning_of_month }

  validates :balance_month, presence: true
  # 同じ口座・同じ月は1つだけ（データベースの一意制約と二重に守る）
  validates :balance_month, uniqueness: { scope: :account_id }
  # マイナスも入れられる（口座の貸越など）。資産の合計からも引かれる
  validates :amount, presence: true, numericality: { only_integer: true }

  # 資産の合計と推移（API-18。ホームの API-17 でも使う）。member_id が nil なら夫婦合計
  # - 合計は、月末残高を入力した、いちばん新しい月の合計
  # - 前の月との差は、その前の月にも入力があるときだけ（なければ nil）
  # - 推移は、入力した月のうち新しいほうから12か月分。入力していない月は飛ばす
  # - 消した（非表示の）口座の過去の残高も含める（口座を解約しても、過去の推移が変わらないように）
  def self.summary(member_id: nil)
    scope = joins(:account)
    scope = scope.where(accounts: { member_id: }) if member_id
    totals = scope.group(:balance_month).sum(:amount)
    months = totals.keys.sort
    latest = months.last
    previous = latest && totals[latest.prev_month]

    { as_of_month: latest&.strftime("%Y-%m"),
      total: latest ? totals[latest] : 0,
      diff_from_prev: previous && totals[latest] - previous,
      trend: months.last(TREND_MONTHS).map { |month| { month: month.strftime("%Y-%m"), total: totals[month] } } }
  end

  # 入力した月末残高を、まとめて保存する（API-20）
  # month：対象の月（その月の1日）。items：[{ account_id: 1, amount: 1200000 }]。空（nil・""）の残高は消す
  # 送られてこなかった口座の残高は、そのまま
  def self.save_month!(month, items)
    transaction do
      Array(items).each do |item|
        account = Account.active.find_by(id: item[:account_id])
        raise InvalidInput, "残高を入れられない口座が含まれています。画面を読み込み直してください" unless account

        save_amount!(account, month, item[:amount])
      end
    end
  end

  def self.save_amount!(account, month, value)
    balance = find_or_initialize_by(account:, balance_month: month)
    return balance.destroy! if value.blank?

    amount = Integer(value.to_s, 10, exception: false)
    raise InvalidInput, "「#{account.bank_name} #{account.label}」の残高は、数字で入力してください" if amount.nil?

    balance.update!(amount:)
  end
  private_class_method :save_amount!
end
