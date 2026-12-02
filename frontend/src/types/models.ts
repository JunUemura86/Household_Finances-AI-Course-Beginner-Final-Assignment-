// データの形（D-4 の JSON の形、D-5 のテーブル）
// 項目名は API と同じスネークケースのまま使う（D-7 2-2 の例外）
import type { Company, Kind, Source } from './codes'

export interface Member {
  id: number
  name: string
}

export interface Account {
  id: number
  member_id: number
  bank_name: string
  label: string
}

export interface Card {
  id: number
  member_id: number
  company: Company
  label: string
  debit_account_id: number
}

export interface Category {
  id: number
  name: string
  kind: Kind
}

export interface CategoryRule {
  id: number
  keyword: string
  category_id: number
}

export interface InsuranceType {
  id: number
  name: string
}

/** 収支の費目（T-11）。amount が null なら均等に分ける */
export interface TransactionItem {
  category_id: number
  amount: number | null
}

/** 費目ごとの金額を計算したもの（API-01 の items） */
export interface ComputedItem extends TransactionItem {
  category_name: string
  computed_amount: number
}

/** 収支（T-07） */
export interface Transaction {
  id: number
  date: string
  kind: Kind
  amount: number
  payee: string
  account_id: number | null
  card_id: number | null
  memo: string
  source: Source
  items: TransactionItem[]
}

/** 予算（T-09）。target_month が null なら「毎月の金額」 */
export interface Budget {
  category_id: number
  target_month: string | null
  amount: number
}

/** 固定費（T-10） */
export interface Recurring {
  id: number
  name: string
  amount: number | null
  category_id: number
  account_id: number
  cycle_months: number
  pay_day: number
  start_month: string
  end_month: string | null
  insurance_id: number | null
  loan_id: number | null
}

/** 月末残高（T-04） */
export interface Balance {
  account_id: number
  balance_month: string
  amount: number
}

/** 保障内容（T-14） */
export interface InsuranceCoverage {
  name: string
  amount: number | null
  unit: string
  note: string
}

/** 保険の書類（T-15）。ファイルそのものは Active Storage が持つ */
export interface InsurancePdf {
  id: number
  file_name: string
  file_size: number
}

/** 保険（T-13） */
export interface Insurance {
  id: number
  insurance_type_id: number
  company: string
  product_name: string
  contractor_member_id: number
  insured_name: string
  beneficiary_name: string
  purpose: string
  coverage_period: string
  start_date: string
  renewal_date: string | null
  maturity_date: string | null
  premium: number
  /** 毎月＝1、毎年＝12、一括払い済み＝0 */
  premium_cycle_months: number
  /** 口座から払うときの引き落とし日（固定費に使う）。テーブル定義に足す予定の項目 */
  pay_day: number | null
  payment_account_id: number | null
  payment_card_id: number | null
  memo: string
  is_active: boolean
  coverages: InsuranceCoverage[]
  pdfs: InsurancePdf[]
}

/** ローン（T-17）。モックの4回目で項目を足す */
export interface Loan {
  id: number
  label: string
  /** モックでは、今月の返済予定額を決め打ちで持つ（本番はサーバーが計算する） */
  mock_monthly_payment: number
}
