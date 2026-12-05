// ローン（SC-11〜SC-13）の API（D-4 3-8・3-9・4-7・4-8）
// 返済予定表の計算はサーバーだけで行う（D-6 4-1）。画面は受け取った結果を表示するだけ
import type { Loan, LoanOverride, LoanPrepayment, LoanRate, ScheduleRow } from '@/types/models'
import { api } from './client'

/** 借入条件（T-17）と、名義人の名前・返済口座の呼び名 */
export type LoanBase = Omit<Loan, 'rates' | 'overrides' | 'prepayments'> & {
  member_name: string
  account_label: string
}

/** 一覧の1件（API-51） */
export interface LoanListItem extends LoanBase {
  balance: number
  progress_rate: number
  payoff_month: string | null
}

/** 概要タブ（API-52 の summary） */
export interface LoanSummary {
  /** 今月の返済が終わったあとの残高 */
  balance: number
  /** 返済の進み具合（％、小数は切り捨て） */
  progress_rate: number
  this_month: { month: string; payment: number; principal: number; interest: number } | null
  current_rate: number
  payoff_month: string | null
}

/** 詳細（API-52）。金利・上書き・繰上返済を登録・修正・削除したときの返事も同じ形 */
export interface LoanDetail extends LoanBase {
  summary: LoanSummary
  rates: LoanRate[]
  overrides: LoanOverride[]
  prepayments: LoanPrepayment[]
  schedule: ScheduleRow[]
}

/**
 * ローンを作る・直すときに送る項目（API-53・54）。rate は作るときだけ（起点の月の金利）。
 * 数は、読めなければ入力した文字のまま送り、サーバーに間違いを返してもらう
 */
export type LoanInput = Omit<
  Loan,
  | 'id'
  | 'rates'
  | 'overrides'
  | 'prepayments'
  | 'original_principal'
  | 'base_balance'
  | 'base_bonus_balance'
  | 'pay_day'
> & {
  original_principal: number | string | null
  base_balance: number | string | null
  base_bonus_balance: number | string | null
  pay_day: number | string | null
  rate?: number | string | null
}

export type LoanRateInput = { start_month: string; rate: number | string | null }
export type LoanOverrideInput = {
  start_month: string
  monthly_amount: number | string | null
  bonus_amount: number | string | null
}
export type LoanPrepaymentInput = Omit<LoanPrepayment, 'id' | 'amount'> & {
  amount: number | string | null
}

/** 試算の1つ分（API-65） */
export interface SimulationCase {
  interest_saved: number
  payoff_month: string | null
  monthly_payment: number
}

export interface SimulationResult {
  loan_id: number
  amount: number
  month: string
  current: SimulationCase
  shorten: SimulationCase
  reduce: SimulationCase
}

// ---- ローン（API-51〜55） ----
export const fetchLoans = () => api.get<{ total_balance: number; loans: LoanListItem[] }>('/loans')
export const fetchLoan = (id: number) => api.get<LoanDetail>(`/loans/${id}`)
export const createLoan = (input: LoanInput) => api.post<LoanDetail>('/loans', input)
export const updateLoan = (id: number, input: LoanInput) =>
  api.patch<LoanDetail>(`/loans/${id}`, input)
export const deleteLoan = (id: number) => api.delete(`/loans/${id}`)

// ---- 金利・上書き・繰上返済（API-56〜64）。返事は計算し直した詳細 ----
export type LoanItemKind = 'rates' | 'overrides' | 'prepayments'
type LoanItemInput = LoanRateInput | LoanOverrideInput | LoanPrepaymentInput

/** 直す・消すときの住所（それ自体の番号だけで分かる：D-4 3-6） */
const itemPath: Record<LoanItemKind, string> = {
  rates: '/loan_rates',
  overrides: '/loan_overrides',
  prepayments: '/loan_prepayments',
}

export const createLoanItem = (loanId: number, kind: LoanItemKind, input: LoanItemInput) =>
  api.post<LoanDetail>(`/loans/${loanId}/${kind}`, input)
export const updateLoanItem = (kind: LoanItemKind, id: number, input: LoanItemInput) =>
  api.patch<LoanDetail>(`${itemPath[kind]}/${id}`, input)
export const deleteLoanItem = (kind: LoanItemKind, id: number) =>
  api.delete<LoanDetail>(`${itemPath[kind]}/${id}`)

// ---- 試算（API-65）。保存しない ----
export const simulateLoan = (id: number, amount: number | string, month: string) =>
  api.get<SimulationResult>(
    `/loans/${id}/simulation?amount=${encodeURIComponent(String(amount))}&month=${month}`,
  )
