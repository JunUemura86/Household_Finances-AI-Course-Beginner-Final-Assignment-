# T-13 保険
class Insurance < ApplicationRecord
  belongs_to :insurance_type
  belongs_to :contractor_member, class_name: "Member"
  belongs_to :payment_account, class_name: "Account", optional: true
  belongs_to :payment_card, class_name: "Card", optional: true

  # 保険を消すときに一緒に消すもの（D-5 4-4）
  has_many :insurance_coverages, -> { order(:sort_order) }, dependent: :destroy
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

  # 一括払い済みか
  def paid_up?
    premium_cycle_months.to_i.zero?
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
end
