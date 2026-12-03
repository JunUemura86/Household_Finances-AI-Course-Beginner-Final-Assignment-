// 収支（SC-02 収支一覧・SC-03 収支の入力・編集）の API（D-4 2-1・4-2・4-3）
// 費目ごとの金額の計算と入力の確かめは、サーバーが行う
import type { ComputedItem, Transaction, TransactionItem } from '@/types/models'
import { api } from './client'

/** サーバーから届く収支の1件（D-4 4-2）。支払いの呼び名・名義・費目名・計算した金額が付いている */
export interface TransactionRecord extends Omit<Transaction, 'items'> {
  payment_label: string
  member_id: number | null
  items: ComputedItem[]
}

/**
 * 収支を作る・直すときに送る項目（D-4 4-3）。記録のしかたはサーバーが決める。
 * 金額は、数として読めなければ入力した文字のまま送り、サーバーに「数字で入力してください」と返してもらう
 */
export interface TransactionInput extends Omit<Transaction, 'id' | 'source' | 'amount' | 'items'> {
  amount: number | string | null
  items: { category_id: TransactionItem['category_id']; amount: number | string | null }[]
}

interface TransactionListResponse {
  month: string
  transactions: TransactionRecord[]
}

/** API-01：その月の収支。memberId が null なら夫婦合計 */
export async function fetchTransactions(
  month: string,
  memberId: number | null,
): Promise<TransactionRecord[]> {
  const query = new URLSearchParams({ month })
  if (memberId !== null) query.set('member_id', String(memberId))
  const response = await api.get<TransactionListResponse>(`/transactions?${query.toString()}`)
  return response.transactions
}

/** API-02：収支を作る */
export const createTransaction = (input: TransactionInput) =>
  api.post<TransactionRecord>('/transactions', input)

/** API-03：収支を直す */
export const updateTransaction = (id: number, input: TransactionInput) =>
  api.patch<TransactionRecord>(`/transactions/${id}`, input)

/** API-04：収支を消す */
export const deleteTransaction = (id: number) => api.delete(`/transactions/${id}`)

/** API-66：選んだ収支をまとめて消す。全部消えるか、全部残るか。返事は消した件数 */
export const bulkDeleteTransactions = (ids: number[]) =>
  api.post<{ deleted_count: number }>('/transactions/bulk_destroy', { ids })
