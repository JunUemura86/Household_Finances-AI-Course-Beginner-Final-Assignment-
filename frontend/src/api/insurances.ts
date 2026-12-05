// 保険（SC-09・SC-10）の API（D-4 3-7）
// 保存するたびに、サーバーが固定費を合わせる（D-4 3-10）
import type { Insurance, InsuranceCoverage, InsurancePdf } from '@/types/models'
import { formatYen } from '@/utils/format'
import { api } from './client'

/** 一覧の1件（API-43）。名前・月あたりの保険料・支払いの呼び名・あと何日が付いている */
export interface InsuranceRecord extends Omit<Insurance, 'coverages' | 'pdfs'> {
  insurance_type_name: string
  contractor_name: string
  monthly_premium: number
  payment_label: string
  /** 次の更新日・満期日まであと何日（日付がなければ null、過ぎていればマイナス） */
  renewal_days_left: number | null
  maturity_days_left: number | null
}

/** 詳細（API-44）。保障内容と PDF の一覧も付いている */
export interface InsuranceDetail extends InsuranceRecord {
  coverages: InsuranceCoverage[]
  pdfs: InsurancePdf[]
}

/**
 * 保険を作る・直すときに送る項目（API-45・46）。
 * 数は、読めなければ入力した文字のまま送り、サーバーに間違いを返してもらう
 */
export interface InsuranceInput extends Omit<
  Insurance,
  'id' | 'premium' | 'pay_day' | 'coverages' | 'pdfs'
> {
  premium: number | string | null
  pay_day: number | string | null
  coverages: { name: string; amount: number | string | null; unit: string; note: string }[]
}

interface InsuranceListResponse {
  total_monthly_premium: number
  insurances: InsuranceRecord[]
}

/** API-43：保険の一覧（解約・満期も含む）と、加入中の保険料の合計（月あたり） */
export const fetchInsurances = () => api.get<InsuranceListResponse>('/insurances')

/** API-44：保険1件の詳細 */
export const fetchInsurance = (id: number) => api.get<InsuranceDetail>(`/insurances/${id}`)

export const createInsurance = (input: InsuranceInput) =>
  api.post<InsuranceDetail>('/insurances', input)
export const updateInsurance = (id: number, input: InsuranceInput) =>
  api.patch<InsuranceDetail>(`/insurances/${id}`, input)
export const deleteInsurance = (id: number) => api.delete(`/insurances/${id}`)

/** API-48：PDF を送って保存する */
export function uploadInsurancePdf(insuranceId: number, file: File): Promise<InsurancePdf> {
  const form = new FormData()
  form.append('file', file)
  return api.post<InsurancePdf>(`/insurances/${insuranceId}/pdfs`, form)
}

/** API-49：PDF を開く住所（ブラウザの新しいタブで開く。ログインの入館証は自動で付く） */
export const insurancePdfUrl = (id: number) => `/api/insurance_pdfs/${id}`

/** API-50：PDF を消す */
export const deleteInsurancePdf = (id: number) => api.delete(`/insurance_pdfs/${id}`)

/** 「月5,000円」「年48,000円」「一括払い済み（500,000円）」のように表す */
export function premiumText(ins: Pick<Insurance, 'premium' | 'premium_cycle_months'>): string {
  if (ins.premium_cycle_months === 0) return `一括払い済み（${formatYen(ins.premium)}）`
  if (ins.premium_cycle_months === 1) return `月${formatYen(ins.premium)}`
  if (ins.premium_cycle_months === 12) return `年${formatYen(ins.premium)}`
  return `${ins.premium_cycle_months}か月ごとに${formatYen(ins.premium)}`
}
