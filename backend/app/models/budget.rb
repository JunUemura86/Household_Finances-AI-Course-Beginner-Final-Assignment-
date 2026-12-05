# T-09 予算（家族全体で1つ）
class Budget < ApplicationRecord
  belongs_to :category

  # 予算の保存で、入力に間違いがあるとき。message はそのまま画面に出す日本語
  class InvalidInput < StandardError; end

  # 年月は、その月の1日の日付で持つ（D-5 1-2）。空なら「毎月の金額」
  normalizes :target_month, with: ->(date) { date.beginning_of_month }

  validates :amount, presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  # 同じ費目・同じ月の予算は1つだけ。「毎月の予算」（空）どうしもここで止める（D-5 3-4）
  validates :target_month, uniqueness: { scope: :category_id }
  validate :category_must_be_expense

  # その月の、使用中の支出の費目ごとの予算と使った金額（API-08。ホームの API-17 でも使う）
  # 予算を決めていない費目も返す。budget は、その月に使う予算（「この月だけ」があれば優先：T-09）。なければ nil
  # 予算は家族全体で1つなので、使った金額は夫婦合計
  def self.month_rows(month)
    budgets = where(target_month: [ nil, month ]).group_by(&:category_id)
    spent = Transaction.spent_by_category(Transaction.in_month(month))

    Category.active.expense.order(:sort_order, :id).map do |category|
      monthly = budgets[category.id]&.find { |b| b.target_month.nil? }&.amount
      month_only = budgets[category.id]&.find { |b| b.target_month.present? }&.amount
      { category_id: category.id, name: category.name, monthly:, month_only:,
        budget: month_only || monthly, spent: spent[category.id] }
    end
  end

  # 「予算を編集」の内容を、まとめて保存する（API-09）
  # month：対象の月（その月の1日）
  # items：[{ category_id: 1, monthly: 60000, month_only: nil }]。空（nil・""）の予算は消す
  # 送られてこなかった費目の予算は、そのまま
  def self.save_month!(month, items)
    transaction do
      Array(items).each do |item|
        category = Category.active.expense.find_by(id: item[:category_id])
        raise InvalidInput, "予算を決められない費目が含まれています。画面を読み込み直してください" unless category

        save_amount!(category, nil, item[:monthly])
        save_amount!(category, month, item[:month_only])
      end
    end
  end

  # 1つの予算を、金額があれば作るか直し、空なら消す
  def self.save_amount!(category, target_month, value)
    budget = find_or_initialize_by(category:, target_month:)
    return budget.destroy! if value.blank?

    amount = Integer(value.to_s, 10, exception: false)
    raise InvalidInput, "「#{category.name}」の予算額は、0以上の数字で入力してください" if amount.nil? || amount.negative?

    budget.update!(amount:)
  end
  private_class_method :save_amount!

  private

  # 予算は支出の費目だけ（要件定義書 T-09）
  def category_must_be_expense
    errors.add(:category, :must_be_expense) if category && !category.expense?
  end
end
