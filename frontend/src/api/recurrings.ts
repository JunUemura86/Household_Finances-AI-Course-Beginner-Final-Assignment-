// 固定費（SC-07）の API（D-4 2-5）
import type { Recurring } from '@/types/models'
import { api } from './client'

/** サーバーから届く固定費の1件。費目名・口座の呼び名が付いている */
export interface RecurringRecord extends Recurring {
  category_name: string
  account_label: string
}

/**
 * 固定費を作る・直すときに送る項目。保険・ローンとのつながりはサーバーが決める。
 * 数は、読めなければ入力した文字のまま送り、サーバーに間違いを返してもらう
 */
export interface RecurringInput {
  name: string
  amount: number | string | null
  category_id: number
  account_id: number
  cycle_months: number | string | null
  pay_day: number | string | null
  start_month: string
  end_month: string | null
}

export const fetchRecurrings = () => api.get<RecurringRecord[]>('/recurrings')
export const createRecurring = (input: RecurringInput) =>
  api.post<RecurringRecord>('/recurrings', input)
export const updateRecurring = (id: number, input: RecurringInput) =>
  api.patch<RecurringRecord>(`/recurrings/${id}`, input)
export const deleteRecurring = (id: number) => api.delete(`/recurrings/${id}`)
