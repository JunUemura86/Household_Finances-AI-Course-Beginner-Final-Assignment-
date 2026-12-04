// 資産・月末残高（SC-08）の API（D-4 3-3）
import { api } from './client'

/** API-18 の返事：資産の合計と推移 */
export interface AssetSummary {
  /** 月末残高を入力した、いちばん新しい月（入力が1つもなければ null） */
  as_of_month: string | null
  total: number
  /** その前の月との差（前の月に入力がなければ null） */
  diff_from_prev: number | null
  /** 入力した月のうち、新しいほうから12か月分 */
  trend: { month: string; total: number }[]
}

/** API-19 の1件：使用中の口座ごとの、その月と先月の残高（入力していなければ null） */
export interface BalanceRow {
  account_id: number
  label: string
  member_id: number
  amount: number | null
  prev_amount: number | null
}

/** 保存するときの1件。空なら null（消す）。数として読めなければ入力した文字のまま送る */
export interface BalanceInput {
  account_id: number
  amount: number | string | null
}

interface BalanceResponse {
  month: string
  balances: BalanceRow[]
}

/** API-18：資産の合計と推移。memberId が null なら夫婦合計 */
export function fetchAssets(memberId: number | null): Promise<AssetSummary> {
  return api.get<AssetSummary>(memberId === null ? '/assets' : `/assets?member_id=${memberId}`)
}

/** API-19：入力欄用の月末残高 */
export async function fetchBalances(month: string): Promise<BalanceRow[]> {
  return (await api.get<BalanceResponse>(`/balances?month=${month}`)).balances
}

/** API-20：月末残高をまとめて保存する。返事は保存したあとの API-19 と同じ */
export async function saveBalances(month: string, balances: BalanceInput[]): Promise<BalanceRow[]> {
  return (await api.put<BalanceResponse>('/balances', { month, balances })).balances
}
