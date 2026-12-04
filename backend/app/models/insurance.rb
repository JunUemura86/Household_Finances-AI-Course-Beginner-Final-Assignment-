# T-13 保険
class Insurance < ApplicationRecord
  belongs_to :insurance_type
  belongs_to :contractor_member, class_name: "Member"
  belongs_to :payment_account, class_name: "Account", optional: true
  belongs_to :payment_card, class_name: "Card", optional: true

  # 固定費の費目の名前（D-6 2-1）
  PREMIUM_CATEGORY_NAME = "保険料".freeze

  # 保険を消すときに一緒に消すもの（D-5 4-4）
  # 保障内容の入力チェックは、保険の側（coverages_must_be_valid）でまとめて行う（validate: false）
  has_many :insurance_coverages, -> { order(:sort_order) }, dependent: :destroy, autosave: true, validate: false
  has_many :insurance_pdfs, dependent: :destroy
  has_many :notification_logs, dependent: :destroy
  has_one :recurring, dependent: :destroy

  validates :company, :product_name, :insured_name, presence: true, length: { maximum: 255 }
  validates :beneficiary_name, :coverage_period, length: { maximum: 255 }
  validates :purpose, presence: true
  validates :start_date, presence: true
  validates :premium, presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  # 毎月＝1、毎年＝12、一括払い済み＝0
  validates :premium_cycle_months, presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :pay_day, numericality: { only_integer: true, greater_than_or_equal_to: 1, less_than_or_equal_to: 31 },
                      allow_nil: true
  validates :is_active, inclusion: { in: [ true, false ] }
  validate :payment_method_must_be_one
  validate :pay_day_required_for_account
  validate :selections_must_be_active
  validate :coverages_must_be_valid
  validate :premium_category_must_exist, if: :needs_recurring?

  # 保存したら、固定費を合わせる（D-4 3-10、D-6 2-1）。保険の保存と同じひとまとまりで行う
  after_save :sync_recurring!

  # 一括払い済みか
  def paid_up?
    premium_cycle_months.to_i.zero?
  end

  # 保険料を「月あたり」に直す（F-21）。一括払い済みは 0
  def monthly_premium
    paid_up? ? 0 : (premium.to_i.to_f / premium_cycle_months).round
  end

  # 支払いの呼び名（カードなら呼び名、口座なら「銀行名 呼び名」）。一括払い済みなら空
  def payment_label
    return "" if paid_up?
    return payment_card.label if payment_card
    return "#{payment_account.bank_name} #{payment_account.label}" if payment_account

    ""
  end

  # 保障内容を、画面から届いた並びのとおりにまるごと置き換える
  # list：[{ name: "入院給付金", amount: 5000, unit: "1日あたり", note: "60日まで" }]
  def assign_coverages(list)
    insurance_coverages.each(&:mark_for_destruction)
    Array(list).each.with_index(1) do |attrs, position|
      insurance_coverages.build(name: attrs[:name].to_s.strip, amount: attrs[:amount].presence,
                                unit: attrs[:unit].to_s.strip, note: attrs[:note].to_s.strip, sort_order: position)
    end
  end

  # 消す印の付いていない保障内容
  def coverages
    insurance_coverages.reject(&:marked_for_destruction?).sort_by(&:sort_order)
  end

  # 固定費を作るか（口座から払う、加入中の、一括払い済みでない保険だけ：D-6 2-1）
  def needs_recurring?
    is_active && !paid_up? && payment_account_id.present? && pay_day.present? && premium.to_i.positive?
  end

  private

  # 一括払い済み以外は、口座かカードのどちらか一方を入れる（D-5 4-5）。両方は入れられない
  def payment_method_must_be_one
    both = payment_account_id.present? && payment_card_id.present?
    neither = payment_account_id.blank? && payment_card_id.blank?
    return unless both || (neither && !paid_up?)

    errors.add(:base, :payment_account_xor_card)
  end

  # 口座から払うときは、引き落とし日が必須（要件定義書 T-13）
  def pay_day_required_for_account
    errors.add(:pay_day, :blank) if payment_account_id.present? && pay_day.blank?
  end

  # 新しく選ぶ保険の種類・口座・カードは、使用中のものだけ。すでに付いている非表示のものは、そのまま残せる
  def selections_must_be_active
    errors.add(:insurance_type, :inactive) if insurance_type && insurance_type_id_changed? && !insurance_type.is_active
    errors.add(:payment_account, :inactive) if payment_account && payment_account_id_changed? && !payment_account.is_active
    errors.add(:payment_card, :inactive) if payment_card && payment_card_id_changed? && !payment_card.is_active
  end

  # 保障内容の入力チェック
  def coverages_must_be_valid
    list = coverages
    errors.add(:coverages, :name_blank) if list.any? { |c| c.name.blank? }
    errors.add(:coverages, :invalid_amount) if list.any? { |c| !c.valid? && c.errors[:amount].any? }
    errors.add(:coverages, :too_long) if list.any? { |c| [ c.name, c.unit, c.note ].any? { |text| text.to_s.length > 255 } }
  end

  # 固定費に使う費目。すでに固定費があれば、今付いている費目を使い続ける（設定で名前を変えても止まらないように）
  # 新しく作るときは、名前が「保険料」の使用中の支出の費目
  def premium_category
    current = recurring&.category
    return current if current&.is_active

    Category.active.expense.find_by(name: PREMIUM_CATEGORY_NAME)
  end

  def premium_category_must_exist
    errors.add(:base, :premium_category_missing) unless premium_category
  end

  # 固定費を合わせる。口座から払う加入中の保険なら作る・直す。それ以外なら、作ってあれば消す
  # 消しても、それまでに記録された収支は残る（収支の固定費とのつながりだけ空になる）
  # 加入中に戻したら、その日からの固定費を新しく作る（止めていた間の分をさかのぼって記録しないため）
  def sync_recurring!
    unless needs_recurring?
      recurring&.destroy!
      association(:recurring).reset # 消した固定費を覚えたままにしない
      return
    end

    target = recurring || build_recurring
    target.update!(name: product_name, amount: premium, category: premium_category, account_id: payment_account_id,
                   cycle_months: premium_cycle_months, pay_day:, start_month: start_date, end_month: nil)
  end
end
