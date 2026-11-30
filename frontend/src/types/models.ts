// データの形（D-4 の JSON の形、D-5 のテーブル）
// 項目名は API と同じスネークケースのまま使う（D-7 2-2 の例外）
import type { Company, Kind } from './codes'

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

export interface InsuranceType {
  id: number
  name: string
}
