// 予算（SC-06）の API（D-4 2-4）。予算は家族全体で1つ（T-09）
import { api } from './client'

/** 支出の費目ごとの予算と使った金額（API-08 の1件） */
export interface BudgetRow {
  category_id: number
  name: string
  /** 毎月の予算（なければ null） */
  monthly: number | null
  /** この月だけの予算（なければ null） */
  month_only: number | null
  /** その月に使う予算（「この月だけ」があれば優先）。予算を決めていなければ null */
  budget: number | null
  /** 使った金額（費目に分けた金額の夫婦合計） */
  spent: number
}

/** 保存するときの1件。空の予算は null（消す）。数として読めなければ入力した文字のまま送る */
export interface BudgetInput {
  category_id: number
  monthly: number | string | null
  month_only: number | string | null
}

interface BudgetResponse {
  month: string
  budgets: BudgetRow[]
}

/** API-08：その月の予算と使った金額（予算を決めていない支出の費目も含む） */
export async function fetchBudgets(month: string): Promise<BudgetRow[]> {
  return (await api.get<BudgetResponse>(`/budgets?month=${month}`)).budgets
}

/** API-09：予算をまとめて保存する。返事は保存したあとの API-08 と同じ */
export async function saveBudgets(month: string, budgets: BudgetInput[]): Promise<BudgetRow[]> {
  return (await api.put<BudgetResponse>('/budgets', { month, budgets })).budgets
}
