# 保険（SC-09 保険一覧・SC-10 保険の詳細・登録・編集、D-4 3-7）
# - API-43 GET    /api/insurances      保険の一覧（解約・満期も含む）と、加入中の保険料の合計（月あたり）
# - API-44 GET    /api/insurances/:id  保険1件の詳細（保障内容・PDF の一覧も含む）
# - API-45 POST   /api/insurances      保険を作る（保障内容も一緒に送る）
# - API-46 PATCH  /api/insurances/:id  保険を直す（保障内容も一緒に送る。送らなければそのまま）
# - API-47 DELETE /api/insurances/:id  保険を消す（保障内容・PDF・通知の送信履歴・固定費も一緒に消える）
# 保存するたびに、モデル（Insurance）が固定費を合わせる（D-4 3-10）
class Api::InsurancesController < ApplicationController
  FIELDS = %i[id insurance_type_id company product_name contractor_member_id insured_name purpose
              start_date renewal_date maturity_date premium premium_cycle_months payment_account_id
              pay_day payment_card_id is_active].freeze

  def index
    insurances = Insurance.includes(:insurance_type, :contractor_member, :payment_account, :payment_card)
                          .order(is_active: :desc, id: :asc)
    render json: { total_monthly_premium: insurances.select(&:is_active).sum(&:monthly_premium),
                   insurances: insurances.map { |insurance| insurance_json(insurance) } }
  end

  def show
    render json: detail_json(Insurance.find(params[:id]))
  end

  def create
    insurance = Insurance.new(insurance_params)
    insurance.assign_coverages(coverages_params)
    insurance.save!
    render json: detail_json(insurance), status: :created
  end

  def update
    insurance = Insurance.find(params[:id])
    insurance.assign_attributes(insurance_params)
    insurance.assign_coverages(coverages_params) if params.key?(:coverages)
    insurance.save!
    render json: detail_json(insurance.reload)
  end

  def destroy
    Insurance.find(params[:id]).destroy!
    head :no_content
  end

  private

  def insurance_params
    params.permit(:insurance_type_id, :company, :product_name, :contractor_member_id, :insured_name,
                  :beneficiary_name, :purpose, :coverage_period, :start_date, :renewal_date, :maturity_date,
                  :premium, :premium_cycle_months, :payment_account_id, :pay_day, :payment_card_id, :memo, :is_active)
  end

  def coverages_params
    params.permit(coverages: %i[name amount unit note])[:coverages]
  end

  # 一覧の1件。名前・月あたりの保険料・支払いの呼び名・あと何日も付け、画面が計算しなくて済むようにする
  # あと何日（renewal_days_left・maturity_days_left）は、日付がなければ null。過ぎていればマイナス
  def insurance_json(insurance)
    insurance.as_json(only: FIELDS).merge(
      beneficiary_name: insurance.beneficiary_name.to_s, coverage_period: insurance.coverage_period.to_s,
      memo: insurance.memo.to_s,
      insurance_type_name: insurance.insurance_type.name, contractor_name: insurance.contractor_member.name,
      monthly_premium: insurance.monthly_premium, payment_label: insurance.payment_label,
      renewal_days_left: days_left(insurance.renewal_date), maturity_days_left: days_left(insurance.maturity_date)
    )
  end

  # 詳細は、保障内容と PDF の一覧も付ける
  def detail_json(insurance)
    insurance_json(insurance).merge(
      coverages: insurance.coverages.map { |c| { name: c.name, amount: c.amount, unit: c.unit.to_s, note: c.note.to_s } },
      pdfs: insurance.insurance_pdfs.includes(file_attachment: :blob).order(:id).map do |pdf|
        { id: pdf.id, file_name: pdf.file.filename.to_s, file_size: pdf.file.byte_size,
          created_at: pdf.created_at.iso8601 }
      end
    )
  end

  def days_left(date)
    (date - Date.current).to_i if date
  end
end
