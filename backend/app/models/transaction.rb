# T-07 収支
class Transaction < ApplicationRecord
  belongs_to :account, optional: true
  belongs_to :card, optional: true
  belongs_to :csv_import, optional: true
  belongs_to :recurring, optional: true

  # 収支の費目（T-11）。「transaction」は Rails がすでに使っている名前なので、
  # 費目の側からは parent_transaction という名前でたどる
  # 費目の入力チェックは、収支の側（items_must_be_valid）でまとめて行う（validate: false）
  has_many :transaction_items, -> { order(:sort_order) },
           inverse_of: :parent_transaction, dependent: :destroy, autosave: true, validate: false

  # 収入か支出か・記録のしかた（D-5 2-1）
  enum :kind, { income: "income", expense: "expense" }, validate: true
  # 「recurring」は固定費へのつながりと名前が重なるので、source_recurring? のように頭に source_ を付ける
  enum :source, { manual: "manual", csv: "csv", recurring: "recurring" }, prefix: true, validate: true

  # CSV から取り込んだ収支で、直せない項目（D-6 3-6）。重複チェックに使うため
  CSV_LOCKED_FIELDS = { date: :date, amount: :amount, payee: :payee, card_id: :card }.freeze

  validates :date, presence: true
  validates :amount, presence: true, numericality: { only_integer: true, allow_nil: true } # 返金はマイナスの支出
  validates :payee, length: { maximum: 255 }
  # 同じ固定費・同じ日付の収支は1つだけ（データベースの一意制約と二重に守る）
  validates :date, uniqueness: { scope: :recurring_id }, if: :recurring_id?
  validate :account_xor_card
  validate :csv_fields_must_not_change, on: :update
  validate :selections_must_be_active
  # 金額の間違いが先に分かるよう、費目のチェックは最後にする
  validate :items_must_be_valid

  # その月の収支（month はその月の1日）
  scope :in_month, ->(month) { where(date: month..month.end_of_month) }

  # 名義で絞る（口座かカードの名義：要件定義書 ③-4）。member_id が nil なら絞らない（夫婦合計）
  def self.of_member(member_id)
    return all if member_id.nil?

    joined = left_joins(:account, :card)
    joined.where(accounts: { member_id: }).or(joined.where(cards: { member_id: }))
  end

  # 収入・支出・差額の合計（ホーム API-17・レポート API-07）
  def self.totals(scope)
    sums = scope.group(:kind).sum(:amount)
    income = sums["income"].to_i
    expense = sums["expense"].to_i
    { income:, expense:, diff: income - expense }
  end

  # 支出の、費目ごとの合計（{ 費目の番号 => 金額 }）。費目に分けた金額（computed_item_amounts）で足す（T-11）
  # 予算（API-08）・レポート（API-07）で使う。scope は数える収支（例：その月の収支）
  def self.spent_by_category(scope)
    scope.expense.includes(:transaction_items).each_with_object(Hash.new(0)) do |transaction, totals|
      transaction.items.zip(transaction.computed_item_amounts).each do |item, amount|
        totals[item.category_id] += amount
      end
    end
  end

  # 費目を、画面から届いた並びのとおりに付け直す（D-4 4-3）
  # list：[{ category_id: 1, amount: nil }, { category_id: 3, amount: 1000 }]。1つ目が「最初の費目」
  # - すでに付いている費目は、その行を使い回す（消した費目でも、そのまま残せるように）
  # - 外した費目は、保存するときに消す
  # - 最初の費目の金額は持たない（いつも「残り」か「均等に分けた分＋端数」になるため）
  def assign_items(list)
    existing = transaction_items.index_by(&:category_id)
    Array(list).each.with_index(1) do |attrs, position|
      category_id = Integer(attrs[:category_id].to_s, exception: false)
      item = existing.delete(category_id) || transaction_items.build(category_id:)
      item.assign_attributes(amount: position == 1 ? nil : attrs[:amount], sort_order: position)
    end
    existing.each_value(&:mark_for_destruction)
  end

  # 付いている費目（消す印の付いたものを除く）を、順番どおりに返す
  def items
    transaction_items.reject(&:marked_for_destruction?).sort_by(&:sort_order)
  end

  # 費目ごとの金額を計算する（T-11）。items と同じ順に並べて返す
  # - 2つ目以降に金額が入っていなければ、均等に分け、割り切れない端数は最初の費目に入れる
  # - 2つ目以降に金額が入っていれば、最初の費目は「残り」
  def computed_item_amounts
    list = items
    return [] if list.empty?

    total = amount.to_i
    rest = list.drop(1)
    if rest.any?(&:amount)
      rest_amounts = rest.map { |item| item.amount.to_i }
      [ total - rest_amounts.sum, *rest_amounts ]
    else
      # 返金（マイナス）のときも、0 に近い方へ切り捨てて分ける
      each = (total.abs / list.size) * (total <=> 0)
      [ total - each * (list.size - 1), *Array.new(list.size - 1, each) ]
    end
  end

  # どちらの名義の収支か（口座・カードの名義から決まる：要件定義書 ③-4）
  def member_id
    card ? card.member_id : account&.member_id
  end

  # 支払いの呼び名（カードなら呼び名、口座なら「銀行名 呼び名」）
  def payment_label
    return card.label if card
    return "#{account.bank_name} #{account.label}" if account

    ""
  end

  private

  # 口座とカードは、どちらか一方だけを入れる（D-5 3-4）
  def account_xor_card
    return if account_id.present? ^ card_id.present?

    errors.add(:base, :account_xor_card)
  end

  # 費目の入力チェック（D-4 4-3）
  def items_must_be_valid
    list = items
    return errors.add(:items, :required) if list.empty? || list.any? { |item| item.category.nil? }
    return errors.add(:items, :duplicated) if list.map(&:category_id).uniq.size < list.size
    return errors.add(:items, :invalid_amount) if list.any? { |item| !item.valid? && item.errors[:amount].any? }

    if kind.present? && list.any? { |item| item.category.kind != kind }
      return errors.add(:items, :kind_mismatch, kind: kind_label)
    end

    rest = list.drop(1)
    return if rest.none?(&:amount)
    return errors.add(:items, :mixed_amounts) unless rest.all?(&:amount)
    # 金額そのものが間違っていれば、合計とは比べない（同じ間違いを2回伝えないため）
    return if errors.include?(:amount)

    rest_sum = rest.sum(&:amount)
    over = amount.to_i >= 0 ? rest_sum > amount.to_i : rest_sum < amount.to_i
    errors.add(:items, :over_amount) if over
  end

  # 新しく選ぶ費目・口座・カードは、使用中のものだけ。
  # すでに付いている非表示のものは、直すときもそのまま残せる（過去の収支を直すたびに選び直しにならないように）
  # 固定費から自動で記録する収支は除く（固定費を登録したときに使用中だったもので、利用者が改めて選んだものではないため）
  def selections_must_be_active
    return if source_recurring?

    errors.add(:account, :inactive) if account && account_id_changed? && !account.is_active
    errors.add(:card, :inactive) if card && card_id_changed? && !card.is_active
    errors.add(:items, :inactive) if items.any? { |item| item.new_record? && item.category&.is_active == false }
  end

  # CSV から取り込んだ収支は、日付・金額・支出先・カードを直せない。費目とメモだけ直せる（D-6 3-6）
  def csv_fields_must_not_change
    return unless source_csv?

    CSV_LOCKED_FIELDS.each do |column, error_name|
      errors.add(error_name, :csv_locked) if will_save_change_to_attribute?(column)
    end
  end

  def kind_label
    I18n.t("activerecord.attributes.transaction.kind_labels.#{kind}")
  end
end
