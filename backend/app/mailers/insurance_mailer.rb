# 保険の更新日・満期日のお知らせメール（F-23、D-6 2-2）
class InsuranceMailer < ApplicationMailer
  # items：[{ product_name:, notify_type: "renewal" | "maturity", target_date:, days_left: }]
  # 送るものが複数あれば、1通にまとめる
  def upcoming(items, to:)
    @items = items
    mail(to:, subject: "【家計簿】保険の更新日・満期日が近づいています（#{items.size}件）")
  end
end
