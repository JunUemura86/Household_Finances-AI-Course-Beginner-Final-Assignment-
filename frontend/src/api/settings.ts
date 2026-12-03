// 設定（SC-14 口座・カード、SC-15 選択肢）の API（D-4 3-4・3-5）
// 消すときは、使われていれば非表示・使われていなければ本当に消す。どちらにするかはサーバーが決める（D-4 3-11）
import type { Account, Card, Category, CategoryRule, InsuranceType, Member } from '@/types/models'
import { api } from './client'

/** 口座を作る・直すときに送る項目（並び順・使用中かはサーバーが決める） */
export type AccountInput = Pick<Account, 'member_id' | 'bank_name' | 'label'>

/** カードを作る・直すときに送る項目 */
export type CardInput = Pick<Card, 'member_id' | 'company' | 'label' | 'debit_account_id'>

/** 振り分けルールを直すときに送る項目 */
export type CategoryRuleInput = Pick<CategoryRule, 'keyword' | 'category_id'>

// ---- 名義（API-21） ----
export const fetchMembers = () => api.get<Member[]>('/members')

// ---- 口座（API-22〜25） ----
export const fetchAccounts = () => api.get<Account[]>('/accounts')
export const createAccount = (input: AccountInput) => api.post<Account>('/accounts', input)
export const updateAccount = (id: number, input: AccountInput) =>
  api.patch<Account>(`/accounts/${id}`, input)
export const deleteAccount = (id: number) => api.delete(`/accounts/${id}`)

// ---- カード（API-26〜29） ----
export const fetchCards = () => api.get<Card[]>('/cards')
export const createCard = (input: CardInput) => api.post<Card>('/cards', input)
export const updateCard = (id: number, input: CardInput) => api.patch<Card>(`/cards/${id}`, input)
export const deleteCard = (id: number) => api.delete(`/cards/${id}`)

// ---- 費目（API-30〜34） ----
export const fetchCategories = () => api.get<Category[]>('/categories')
export const createCategory = (input: Pick<Category, 'name' | 'kind'>) =>
  api.post<Category>('/categories', input)
/** 変えられるのは名前だけ（収入か支出かは、作ったあとに変えない） */
export const renameCategory = (id: number, name: string) =>
  api.patch<Category>(`/categories/${id}`, { name })
export const deleteCategory = (id: number) => api.delete(`/categories/${id}`)
/** 使用中の費目全部の番号を、新しい並びの順に送る。返事は保存したあとの一覧 */
export const saveCategoryOrder = (ids: number[]) =>
  api.put<Category[]>('/categories/order', { ids })

// ---- 保険の種類（API-35〜39） ----
export const fetchInsuranceTypes = () => api.get<InsuranceType[]>('/insurance_types')
export const createInsuranceType = (name: string) =>
  api.post<InsuranceType>('/insurance_types', { name })
export const renameInsuranceType = (id: number, name: string) =>
  api.patch<InsuranceType>(`/insurance_types/${id}`, { name })
export const deleteInsuranceType = (id: number) => api.delete(`/insurance_types/${id}`)
export const saveInsuranceTypeOrder = (ids: number[]) =>
  api.put<InsuranceType[]>('/insurance_types/order', { ids })

// ---- 振り分けルール（API-40〜42。作るのは CSV の取り込みのとき） ----
export const fetchCategoryRules = () => api.get<CategoryRule[]>('/category_rules')
export const updateCategoryRule = (id: number, input: CategoryRuleInput) =>
  api.patch<CategoryRule>(`/category_rules/${id}`, input)
export const deleteCategoryRule = (id: number) => api.delete(`/category_rules/${id}`)
