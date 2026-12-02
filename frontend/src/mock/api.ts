// 画面モック用の計算（本番ではサーバーが計算して API で返す部分：D-4、D-6）
import { mockDb, nextId } from './data'
import type {
  Category,
  ComputedItem,
  Insurance,
  Loan,
  ScheduleRow,
  Transaction,
} from '@/types/models'
import { addMonths, daysUntil, monthOf, today } from '@/utils/date'
import { buildSchedule, rateAt } from './loanCalc'
import { formatYen } from '@/utils/format'

// ---- 名前を引く ----

export function categoryName(id: number): string {
  return mockDb.categories.find((c) => c.id === id)?.name ?? '（不明）'
}

export function accountLabel(id: number): string {
  const a = mockDb.accounts.find((x) => x.id === id)
  return a ? `${a.bank_name} ${a.label}` : '（不明）'
}

export function memberName(id: number): string {
  return mockDb.members.find((m) => m.id === id)?.name ?? ''
}

/** 支払いの呼び名（口座かカード） */
export function paymentLabel(t: Pick<Transaction, 'account_id' | 'card_id'>): string {
  if (t.card_id) return mockDb.cards.find((c) => c.id === t.card_id)?.label ?? ''
  if (t.account_id) return accountLabel(t.account_id)
  return ''
}

/** 収支がどちらの名義のものか（口座・カードの名義から決まる：③-4 のルール） */
export function memberOf(t: Pick<Transaction, 'account_id' | 'card_id'>): number | null {
  if (t.card_id) return mockDb.cards.find((c) => c.id === t.card_id)?.member_id ?? null
  if (t.account_id) return mockDb.accounts.find((a) => a.id === t.account_id)?.member_id ?? null
  return null
}

/** 使用中の支出の費目（非表示にしたものは選択肢に出さない） */
export function expenseCategories(): Category[] {
  return mockDb.categories.filter((c) => c.kind === 'expense' && c.is_active)
}

export const activeCategories = () => mockDb.categories.filter((c) => c.is_active)
export const activeAccounts = () => mockDb.accounts.filter((a) => a.is_active)
export const activeCards = () => mockDb.cards.filter((c) => c.is_active)
export const activeInsuranceTypes = () => mockDb.insuranceTypes.filter((t) => t.is_active)

// ---- 費目ごとの金額（T-11 のルール） ----

/**
 * 金額をどれにも入れていなければ均等に分け、端数は最初の費目に入れる。
 * 2つ目以降に金額を入れていれば、最初の費目は「残り」になる。
 */
export function computeItems(t: Pick<Transaction, 'amount' | 'items'>): ComputedItem[] {
  const items = t.items
  if (items.length === 0) return []
  const rest = items.slice(1)
  const fixed = rest.some((i) => i.amount !== null)
  let amounts: number[]
  if (fixed) {
    const restSum = rest.reduce((sum, i) => sum + (i.amount ?? 0), 0)
    amounts = [t.amount - restSum, ...rest.map((i) => i.amount ?? 0)]
  } else {
    const each = Math.trunc(t.amount / items.length)
    const remainder = t.amount - each * items.length
    amounts = items.map((_, index) => (index === 0 ? each + remainder : each))
  }
  return items.map((item, index) => ({
    ...item,
    category_name: categoryName(item.category_id),
    computed_amount: amounts[index],
  }))
}

// ---- 一覧・集計 ----

/** その月の収支（API-01）。memberId が null なら夫婦合計 */
export function transactionsOf(month: string, memberId: number | null): Transaction[] {
  return mockDb.transactions.filter(
    (t) => monthOf(t.date) === month && (memberId === null || memberOf(t) === memberId),
  )
}

export interface MonthSummary {
  income: number
  expense: number
  diff: number
}

export function summaryOf(month: string, memberId: number | null): MonthSummary {
  let income = 0
  let expense = 0
  for (const t of transactionsOf(month, memberId)) {
    if (t.kind === 'income') income += t.amount
    else expense += t.amount
  }
  return { income, expense, diff: income - expense }
}

/** 費目ごとの支出（分けた金額で集計する：T-11） */
export function expenseByCategory(
  month: string,
  memberId: number | null,
): { category_id: number; name: string; amount: number }[] {
  const totals = new Map<number, number>()
  for (const t of transactionsOf(month, memberId)) {
    if (t.kind !== 'expense') continue
    for (const item of computeItems(t)) {
      totals.set(item.category_id, (totals.get(item.category_id) ?? 0) + item.computed_amount)
    }
  }
  return [...totals.entries()]
    .map(([category_id, amount]) => ({ category_id, name: categoryName(category_id), amount }))
    .filter((row) => row.amount > 0)
    .sort((a, b) => b.amount - a.amount)
}

/** 支出先ランキング（F-32） */
export function payeeRanking(
  month: string,
  memberId: number | null,
  limit = 10,
): { payee: string; amount: number; count: number }[] {
  const totals = new Map<string, { amount: number; count: number }>()
  for (const t of transactionsOf(month, memberId)) {
    if (t.kind !== 'expense' || !t.payee) continue
    const row = totals.get(t.payee) ?? { amount: 0, count: 0 }
    row.amount += t.amount
    row.count += 1
    totals.set(t.payee, row)
  }
  return [...totals.entries()]
    .map(([payee, row]) => ({ payee, ...row }))
    .sort((a, b) => b.amount - a.amount)
    .slice(0, limit)
}

/** 選んだ月までの12か月の収入・支出（F-10） */
export function trendOf(
  month: string,
  memberId: number | null,
): { month: string; income: number; expense: number }[] {
  return Array.from({ length: 12 }, (_, i) => {
    const m = addMonths(month, i - 11)
    const s = summaryOf(m, memberId)
    return { month: m, income: s.income, expense: s.expense }
  })
}

// ---- 予算（API-08） ----

export interface BudgetStatus {
  category_id: number
  name: string
  monthly: number | null
  month_only: number | null
  budget: number
  spent: number
  rate: number
}

/** 予算を決めている費目の、予算・使った金額・使った割合。予算は家族全体で1つ（F-12） */
export function budgetStatusOf(month: string): BudgetStatus[] {
  const spentByCategory = new Map(
    expenseByCategory(month, null).map((row) => [row.category_id, row.amount]),
  )
  const result: BudgetStatus[] = []
  for (const c of expenseCategories()) {
    const monthly =
      mockDb.budgets.find((b) => b.category_id === c.id && b.target_month === null)?.amount ?? null
    const monthOnly =
      mockDb.budgets.find((b) => b.category_id === c.id && b.target_month === month)?.amount ?? null
    // 「この月だけの金額」があれば、「毎月の金額」より優先する（T-09）
    const budget = monthOnly ?? monthly
    if (budget === null) continue
    const spent = spentByCategory.get(c.id) ?? 0
    result.push({
      category_id: c.id,
      name: c.name,
      monthly,
      month_only: monthOnly,
      budget,
      spent,
      rate: budget > 0 ? Math.round((spent / budget) * 100) : 0,
    })
  }
  return result
}

// ---- 資産・お知らせ（ホーム：API-17） ----

/** 月末残高を入力した、いちばん新しい月の合計と、その前の月との差（D-4 4-6） */
export function assetSummaryOf(memberId: number | null): {
  as_of_month: string | null
  total: number
  diff_from_prev: number
} {
  const accountIds = mockDb.accounts
    .filter((a) => memberId === null || a.member_id === memberId)
    .map((a) => a.id)
  const rows = mockDb.balances.filter((b) => accountIds.includes(b.account_id))
  if (rows.length === 0) return { as_of_month: null, total: 0, diff_from_prev: 0 }
  const latest = rows
    .map((b) => b.balance_month)
    .sort()
    .at(-1) as string
  const prev = addMonths(latest, -1)
  const sum = (month: string) =>
    rows.filter((b) => b.balance_month === month).reduce((s, b) => s + b.amount, 0)
  return { as_of_month: latest, total: sum(latest), diff_from_prev: sum(latest) - sum(prev) }
}

/** 更新日・満期日まで30日以内の保険（NF-19） */
export function upcomingInsurances(): {
  insurance_id: number
  product_name: string
  notify_type: 'renewal' | 'maturity'
  target_date: string
  days_left: number
}[] {
  const result = []
  for (const ins of mockDb.insurances.filter((x) => x.is_active)) {
    const targets = [
      ['renewal', ins.renewal_date],
      ['maturity', ins.maturity_date],
    ] as const
    for (const [notifyType, date] of targets) {
      if (!date) continue
      const daysLeft = daysUntil(date)
      if (daysLeft >= 0 && daysLeft <= 30) {
        result.push({
          insurance_id: ins.id,
          product_name: ins.product_name,
          notify_type: notifyType,
          target_date: date,
          days_left: daysLeft,
        })
      }
    }
  }
  return result.sort((a, b) => a.days_left - b.days_left)
}

// ---- 資産（SC-08：API-18・API-19） ----

/** 月末残高を入力した月のうち、新しいほうから12か月分の合計（F-17） */
export function assetTrendOf(memberId: number | null): { month: string; total: number }[] {
  const accountIds = mockDb.accounts
    .filter((a) => memberId === null || a.member_id === memberId)
    .map((a) => a.id)
  const rows = mockDb.balances.filter((b) => accountIds.includes(b.account_id))
  const months = [...new Set(rows.map((b) => b.balance_month))].sort().slice(-12)
  return months.map((month) => ({
    month,
    total: rows.filter((b) => b.balance_month === month).reduce((s, b) => s + b.amount, 0),
  }))
}

/** その口座・その月の月末残高（入力していなければ null） */
export function balanceOf(accountId: number, month: string): number | null {
  return (
    mockDb.balances.find((b) => b.account_id === accountId && b.balance_month === month)?.amount ??
    null
  )
}

// ---- 保険（SC-09・SC-10：API-43〜API-47） ----

export function insuranceTypeName(id: number): string {
  return mockDb.insuranceTypes.find((t) => t.id === id)?.name ?? '（不明）'
}

/** 保険料を「月あたり」に直す（F-21）。一括払い済みは 0 */
export function monthlyPremium(ins: Pick<Insurance, 'premium' | 'premium_cycle_months'>): number {
  if (ins.premium_cycle_months <= 0) return 0
  return Math.round(ins.premium / ins.premium_cycle_months)
}

/** 「月5,000円」「年48,000円」「一括払い済み」のように表す */
export function premiumText(ins: Pick<Insurance, 'premium' | 'premium_cycle_months'>): string {
  if (ins.premium_cycle_months === 0) return `一括払い済み（${formatYen(ins.premium)}）`
  if (ins.premium_cycle_months === 1) return `月${formatYen(ins.premium)}`
  if (ins.premium_cycle_months === 12) return `年${formatYen(ins.premium)}`
  return `${ins.premium_cycle_months}か月ごとに${formatYen(ins.premium)}`
}

/** 保険の支払いの呼び名 */
export function insurancePaymentLabel(ins: Insurance): string {
  if (ins.premium_cycle_months === 0) return '（一括払い済み）'
  if (ins.payment_card_id)
    return mockDb.cards.find((c) => c.id === ins.payment_card_id)?.label ?? ''
  if (ins.payment_account_id) {
    const day = ins.pay_day ? `（毎回${ins.pay_day}日）` : ''
    return `${accountLabel(ins.payment_account_id)}${day}`
  }
  return ''
}

/**
 * 口座から払う加入中の保険は、固定費にも自動で登録する（F-07、D-4 3-10）
 * カード払い・一括払い済み・解約した保険は、固定費を消す
 */
export function syncInsuranceRecurring(ins: Insurance): void {
  const index = mockDb.recurrings.findIndex((r) => r.insurance_id === ins.id)
  const needed =
    ins.is_active &&
    ins.premium_cycle_months > 0 &&
    ins.payment_account_id !== null &&
    ins.pay_day !== null
  if (!needed) {
    if (index >= 0) mockDb.recurrings.splice(index, 1)
    return
  }
  const data = {
    name: ins.product_name,
    amount: ins.premium,
    category_id: mockDb.categories.find((c) => c.name === '保険料')?.id ?? 0,
    account_id: ins.payment_account_id as number,
    cycle_months: ins.premium_cycle_months,
    pay_day: ins.pay_day as number,
    start_month: monthOf(ins.start_date),
    end_month: null,
    insurance_id: ins.id,
    loan_id: null,
  }
  if (index >= 0) Object.assign(mockDb.recurrings[index], data)
  else mockDb.recurrings.push({ id: nextId(mockDb.recurrings), ...data })
}

// ---- ローン（SC-11〜SC-13：API-51・API-52・API-65） ----

/** 返済予定表（API-52 の schedule） */
export function loanScheduleOf(loan: Loan): ScheduleRow[] {
  return buildSchedule(loan)
}

export interface LoanSummary {
  balance: number
  progress_rate: number
  this_month: ScheduleRow | null
  current_rate: number
  payoff_month: string | null
}

/** 概要（API-52 の summary）。残高は今月の返済が終わったあとの残高（D-4 4-7） */
export function loanSummaryOf(loan: Loan): LoanSummary {
  const rows = loanScheduleOf(loan)
  const thisMonth = monthOf(today())
  const thisRow = rows.find((r) => r.month === thisMonth) ?? null
  const done = rows.filter((r) => r.month <= thisMonth)
  const balance = done.length ? (done.at(-1) as ScheduleRow).balance : loan.base_balance
  return {
    balance,
    progress_rate: Math.floor(
      ((loan.original_principal - balance) / loan.original_principal) * 100,
    ),
    this_month: thisRow,
    current_rate: rateAt(loan, thisMonth),
    payoff_month: rows.at(-1)?.month ?? null,
  }
}

const sumInterest = (rows: ScheduleRow[]) => rows.reduce((s, r) => s + r.interest, 0)

export interface SimulationResult {
  current: { payoff_month: string | null; monthly_payment: number }
  shorten: { interest_saved: number; payoff_month: string | null; monthly_payment: number }
  reduce: { interest_saved: number; payoff_month: string | null; monthly_payment: number }
}

/**
 * 繰上返済の試算（API-65、D-6 4-7）。毎月分に対して行い、今の金利が続くと仮定する
 * 入力の間違いがあれば、日本語のメッセージを返す
 */
export function simulatePrepayment(
  loan: Loan,
  amount: number,
  month: string,
): SimulationResult | string {
  const base = loanScheduleOf(loan)
  const thisMonth = monthOf(today())
  const payoff = base.at(-1)?.month ?? thisMonth
  if (month < thisMonth || month > payoff) {
    return '時期は、今月から完済予定の月までの間で選んでください'
  }
  const balanceThen = base.find((r) => r.month === month)?.balance ?? 0
  if (amount >= balanceThen) return '金額が残高を超えています'

  const paymentAfter = (rows: ScheduleRow[]) =>
    rows.find((r) => r.month === addMonths(month, 1))?.payment ?? 0
  const run = (type: 'shorten' | 'reduce') => {
    const rows = buildSchedule(loan, [
      { id: 0, paid_month: month, amount, prepay_type: type, target: 'monthly', memo: '' },
    ])
    return {
      interest_saved: sumInterest(base) - sumInterest(rows),
      payoff_month: rows.at(-1)?.month ?? null,
      monthly_payment: paymentAfter(rows),
    }
  }
  return {
    current: { payoff_month: payoff, monthly_payment: paymentAfter(base) },
    shorten: run('shorten'),
    reduce: run('reduce'),
  }
}

/** ローンから作る固定費（F-07）。金額は空にし、その月の返済予定額を使う */
export function syncLoanRecurring(loan: Loan): void {
  const index = mockDb.recurrings.findIndex((r) => r.loan_id === loan.id)
  if (!loan.is_active) {
    if (index >= 0) mockDb.recurrings.splice(index, 1)
    return
  }
  const categoryName =
    loan.loan_type === 'housing'
      ? '住宅ローン返済'
      : loan.loan_type === 'car'
        ? 'カーローン返済'
        : 'その他'
  const data = {
    name: loan.label,
    amount: null,
    category_id: mockDb.categories.find((c) => c.name === categoryName)?.id ?? 0,
    account_id: loan.account_id,
    cycle_months: 1,
    pay_day: loan.pay_day,
    start_month: addMonths(loan.base_month, 1),
    end_month: null,
    insurance_id: null,
    loan_id: loan.id,
  }
  if (index >= 0) Object.assign(mockDb.recurrings[index], data)
  else mockDb.recurrings.push({ id: nextId(mockDb.recurrings), ...data })
}

// ---- 設定（SC-14・SC-15：消すときのルール D-4 3-11） ----

/** 使われていれば非表示（is_active を false）、使われていなければ本当に消す */
function hideOrRemove<T extends { id: number; is_active: boolean }>(
  list: T[],
  id: number,
  isUsed: boolean,
): void {
  const index = list.findIndex((x) => x.id === id)
  if (index < 0) return
  if (isUsed) list[index].is_active = false
  else list.splice(index, 1)
}

export function deleteAccount(id: number): void {
  const used =
    mockDb.transactions.some((t) => t.account_id === id) ||
    mockDb.balances.some((b) => b.account_id === id) ||
    mockDb.cards.some((c) => c.debit_account_id === id) ||
    mockDb.recurrings.some((r) => r.account_id === id) ||
    mockDb.insurances.some((i) => i.payment_account_id === id) ||
    mockDb.loans.some((l) => l.account_id === id)
  hideOrRemove(mockDb.accounts, id, used)
}

export function deleteCard(id: number): void {
  const used =
    mockDb.transactions.some((t) => t.card_id === id) ||
    mockDb.insurances.some((i) => i.payment_card_id === id)
  hideOrRemove(mockDb.cards, id, used)
}

export function deleteCategory(id: number): void {
  const used =
    mockDb.transactions.some((t) => t.items.some((i) => i.category_id === id)) ||
    mockDb.budgets.some((b) => b.category_id === id) ||
    mockDb.categoryRules.some((r) => r.category_id === id) ||
    mockDb.recurrings.some((r) => r.category_id === id)
  hideOrRemove(mockDb.categories, id, used)
}

export function deleteInsuranceType(id: number): void {
  const used = mockDb.insurances.some((i) => i.insurance_type_id === id)
  hideOrRemove(mockDb.insuranceTypes, id, used)
}
