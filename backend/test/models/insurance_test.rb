require "test_helper"

# T-13 保険の入力チェック（D-8 ②）
class InsuranceTest < ActiveSupport::TestCase
  def build_insurance(**attrs)
    Insurance.new({ insurance_type: insurance_types(:medical), company: "〇〇生命", product_name: "〇〇がん保険",
                    contractor_member: members(:wife), insured_name: "妻", purpose: "がんの治療費にそなえる",
                    start_date: Date.new(2026, 1, 1), premium: 2000, premium_cycle_months: 1,
                    payment_card: cards(:husband_rakuten) }.merge(attrs))
  end

  test "テスト用のデータは正しい" do
    assert insurances(:medical).valid?
    assert insurances(:car).valid?
  end

  test "口座とカードの両方は入れられない（D-5 4-5）" do
    insurance = build_insurance(payment_account: accounts(:wife_living), pay_day: 10)

    assert_not insurance.valid?
    assert_includes insurance.errors.full_messages,
                    "支払い口座か支払いカードのどちらか一方を選んでください（一括払い済みなら空でよい）"
  end

  test "一括払い済み以外で、口座もカードもなければ止める" do
    assert_not build_insurance(payment_card: nil).valid?
  end

  test "一括払い済み（周期が0）なら、口座もカードも空でよい" do
    assert build_insurance(payment_card: nil, premium_cycle_months: 0).valid?
  end

  test "口座から払うときは、引き落とし日が必須" do
    insurance = build_insurance(payment_card: nil, payment_account: accounts(:wife_living))

    assert_not insurance.valid?
    assert_includes insurance.errors.full_messages, "引き落とし日を入力してください"
  end

  test "加入目的が空なら止める" do
    insurance = build_insurance(purpose: "")

    assert_not insurance.valid?
    assert_includes insurance.errors.full_messages, "加入目的を入力してください"
  end

  test "保険を消すと、保障内容・通知の送信履歴・ひもづく固定費も一緒に消える（D-5 4-4）" do
    insurance = insurances(:medical)
    insurance.notification_logs.create!(notify_type: "renewal", target_date: Date.new(2027, 1, 1), days_before: 30,
                                        sent_at: Time.current, result: "success")

    assert_difference -> { InsuranceCoverage.count } => -1, -> { NotificationLog.count } => -1,
                      -> { Recurring.count } => -1 do
      insurance.destroy!
    end
  end

  test "固定費を消しても、記録された収支は残る" do
    transaction = Transaction.new(date: Date.new(2026, 10, 26), kind: "expense", amount: 3000,
                                  account: accounts(:husband_salary), source: "recurring",
                                  recurring: recurrings(:medical_insurance))
    transaction.transaction_items.build(category: categories(:insurance_premium), sort_order: 1)
    transaction.save!

    insurances(:medical).destroy!

    assert_nil transaction.reload.recurring_id
  end
end
