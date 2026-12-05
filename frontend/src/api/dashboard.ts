// ホーム（SC-01）とレポート（SC-05）の API（D-4 2-3・3-2・4-6）
// どちらも1画面分をまとめて受け取る。集計はサーバーが行う
import type { NotifyType } from '@/types/codes'
import type { AssetSummary } from './assets'
import { api } from './client'

/** API-17 ホーム */
export interface Dashboard {
  month: string
  summary: { income: number; expense: number; diff: number }
  assets: Omit<AssetSummary, 'trend'>
  /** 使った割合（rate、％）が高い順に3つ。予算は家族全体で1つ */
  budgets: {
    category_id: number
    category_name: string
    budget: number
    spent: number
    rate: number
  }[]
  /** 更新日・満期日まで30日以内の保険（近い順） */
  upcoming: {
    insurance_id: number
    product_name: string
    notify_type: NotifyType
    target_date: string
    days_left: number
  }[]
}

/** API-07 レポート */
export interface Report {
  month: string
  /** 選んだ月までの12か月 */
  trend: { month: string; income: number; expense: number }[]
  /** 費目ごとの支出（金額の大きい順） */
  by_category: { category_id: number; name: string; amount: number }[]
  /** 支出先ランキング（上位10件） */
  payees: { payee: string; amount: number; count: number }[]
}

const memberQuery = (memberId: number | null) => (memberId === null ? '' : `member_id=${memberId}`)

export const fetchDashboard = (memberId: number | null) =>
  api.get<Dashboard>(`/dashboard?${memberQuery(memberId)}`)

export const fetchReport = (month: string, memberId: number | null) =>
  api.get<Report>(`/reports?month=${month}&${memberQuery(memberId)}`)
