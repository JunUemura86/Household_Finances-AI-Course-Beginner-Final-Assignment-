// 画面モック用の作り物のデータ（docs/design/README.md「この後の進め方」）
// 銀行名・お店・金額はすべて架空。本番では api/ からサーバーのデータを受け取る形に置き換える
import { reactive } from 'vue'
import type {
  Account,
  Balance,
  Budget,
  Card,
  Category,
  CategoryRule,
  Insurance,
  InsuranceType,
  Loan,
  Member,
  Recurring,
  Transaction,
  TransactionItem,
} from '@/types/models'
import { addDays, addMonths, dateIn, monthOf, today } from '@/utils/date'
import { buildSchedule } from './loanCalc'

/** その月の返済予定額。予定表より前の月は、最初の月の額を使う */
export function loanPaymentIn(loan: Loan, month: string): number {
  const rows = buildSchedule(loan)
  return (rows.find((r) => r.month === month) ?? rows[0])?.payment ?? 0
}

// ---- 名義・口座・カード ----

const members: Member[] = [
  { id: 1, name: '夫' },
  { id: 2, name: '妻' },
]

const accounts: Account[] = [
  { id: 1, member_id: 1, bank_name: 'さくら銀行', label: '給与口座', is_active: true },
  { id: 2, member_id: 2, bank_name: 'みどり銀行', label: '生活費口座', is_active: true },
  { id: 3, member_id: 2, bank_name: 'あおぞら信金', label: '貯金口座', is_active: true },
]

const cards: Card[] = [
  {
    id: 1,
    member_id: 1,
    company: 'rakuten',
    label: '夫の楽天カード',
    debit_account_id: 1,
    is_active: true,
  },
  {
    id: 2,
    member_id: 2,
    company: 'rakuten',
    label: '妻の楽天カード',
    debit_account_id: 2,
    is_active: true,
  },
]

// ---- 費目（要件定義書 ③-5 の最初から用意しておくもの） ----

const expenseNames = [
  '食費',
  '外食',
  '日用品',
  '住居費',
  '住宅ローン返済',
  '水道光熱費',
  '通信費',
  '保険料',
  '車両費',
  'カーローン返済',
  '交通費',
  '医療費',
  '教育費',
  '子ども関連',
  '衣服・美容',
  '趣味・娯楽',
  'お出かけ',
  '交際費',
  '税金・社会保険',
  'その他',
]
const incomeNames = ['給与', '賞与', '臨時収入', 'その他収入']

const categories: Category[] = [
  ...expenseNames.map((name, i) => ({
    id: i + 1,
    name,
    kind: 'expense' as const,
    is_active: true,
  })),
  ...incomeNames.map((name, i) => ({ id: 21 + i, name, kind: 'income' as const, is_active: true })),
]

/** 費目の名前から番号を引く（データを作るときだけ使う） */
const cat = (name: string): number => {
  const found = categories.find((c) => c.name === name)
  if (!found) throw new Error(`費目がありません：${name}`)
  return found.id
}

const insuranceTypes: InsuranceType[] = [
  '生命保険（死亡保障）',
  '医療保険',
  'がん保険',
  '介護保険',
  '学資保険',
  '個人年金保険',
  '収入保障保険',
  '自動車保険',
  '火災保険（地震保険を含む）',
  '傷害保険',
  'その他',
].map((name, i) => ({ id: i + 1, name, is_active: true }))

// ---- 保険・ローン（3回目・4回目で項目を足す） ----

const todayStr = today()
const thisMonth = monthOf(todayStr)

const insurances: Insurance[] = [
  {
    id: 1,
    insurance_type_id: 2,
    company: 'ひだまり生命',
    product_name: 'あんしん医療保険',
    contractor_member_id: 1,
    insured_name: '夫',
    beneficiary_name: '妻',
    purpose: '夫が入院・手術をしたときの医療費と、働けない間の収入の減少に備える。',
    coverage_period: '10年（更新あり）',
    start_date: '2016-04-01',
    renewal_date: addDays(todayStr, 12),
    maturity_date: null,
    premium: 5000,
    premium_cycle_months: 1,
    pay_day: 10,
    payment_account_id: 2,
    payment_card_id: null,
    memo: '',
    is_active: true,
    coverages: [
      { name: '入院給付金', amount: 5000, unit: '1日あたり', note: '60日まで' },
      { name: '手術給付金', amount: 50000, unit: '1回あたり', note: '' },
    ],
    pdfs: [{ id: 1, file_name: '保険証券.pdf', file_size: 820_000 }],
  },
  {
    id: 2,
    insurance_type_id: 5,
    company: 'こもれび生命',
    product_name: 'すくすく学資保険',
    contractor_member_id: 2,
    insured_name: '長男',
    beneficiary_name: '妻',
    purpose: '長男の大学の入学金と授業料に備える。',
    coverage_period: '18歳満期',
    start_date: '2021-04-01',
    renewal_date: null,
    maturity_date: '2038-03-01',
    premium: 10000,
    premium_cycle_months: 1,
    pay_day: 10,
    payment_account_id: 2,
    payment_card_id: null,
    memo: '',
    is_active: true,
    coverages: [{ name: '満期保険金', amount: 2_000_000, unit: '一時金', note: '' }],
    pdfs: [],
  },
  {
    id: 3,
    insurance_type_id: 8,
    company: 'そよかぜ損保',
    product_name: 'まもる自動車保険',
    contractor_member_id: 1,
    insured_name: '夫',
    beneficiary_name: '',
    purpose: '自動車事故の相手への賠償と、自分の車の修理に備える。',
    coverage_period: '1年',
    start_date: '2025-01-15',
    renewal_date: addDays(todayStr, 45),
    maturity_date: null,
    premium: 48000,
    premium_cycle_months: 12,
    pay_day: null,
    payment_account_id: null,
    payment_card_id: 1,
    memo: '更新のときに、ほかの保険会社の見積もりと比べる。',
    is_active: true,
    coverages: [
      { name: '対人賠償', amount: null, unit: '', note: '無制限' },
      { name: '車両保険', amount: 1_500_000, unit: '一時金', note: '' },
    ],
    pdfs: [],
  },
  {
    id: 4,
    insurance_type_id: 1,
    company: 'ひだまり生命',
    product_name: 'かぞく終身保険',
    contractor_member_id: 1,
    insured_name: '夫',
    beneficiary_name: '妻',
    purpose: '夫に万一のことがあったときの、家族の生活費とお葬式の費用に備える。',
    coverage_period: '終身',
    start_date: '2015-06-01',
    renewal_date: null,
    maturity_date: null,
    premium: 1_200_000,
    premium_cycle_months: 0,
    pay_day: null,
    payment_account_id: null,
    payment_card_id: null,
    memo: '保険料は一括で払い済み。',
    is_active: true,
    coverages: [{ name: '死亡保険金', amount: 10_000_000, unit: '一時金', note: '' }],
    pdfs: [],
  },
  {
    id: 5,
    insurance_type_id: 3,
    company: 'あおば生命',
    product_name: 'まえむきがん保険',
    contractor_member_id: 2,
    insured_name: '妻',
    beneficiary_name: '',
    purpose: '妻ががんになったときの治療費に備える（ほかの保険に入り直したため解約）。',
    coverage_period: '終身',
    start_date: '2014-10-01',
    renewal_date: null,
    maturity_date: null,
    premium: 2500,
    premium_cycle_months: 1,
    pay_day: 27,
    payment_account_id: 2,
    payment_card_id: null,
    memo: '2024年に解約。',
    is_active: false,
    coverages: [{ name: 'がん診断給付金', amount: 1_000_000, unit: '一時金', note: '' }],
    pdfs: [],
  },
]

// 計算の起点は、1年前の月（そこから先をモックの簡単な計算で出す）
const loanBase = addMonths(thisMonth, -12)

const loans: Loan[] = [
  {
    id: 1,
    member_id: 1,
    account_id: 1,
    label: '住宅ローン（夫）',
    loan_type: 'housing',
    lender: 'さくら銀行',
    original_principal: 30_000_000,
    final_month: '2052-03',
    base_month: loanBase,
    base_balance: 24_000_000,
    base_bonus_balance: 0,
    repayment_method: 'equal_payment',
    rate_type: 'variable',
    five_year_rule: true,
    next_review_month: '2027-04',
    pay_day: 27,
    bonus_month_1: null,
    bonus_month_2: null,
    is_active: true,
    rates: [
      { id: 1, start_month: loanBase, rate: 0.375 },
      { id: 2, start_month: addMonths(thisMonth, -5), rate: 0.475 },
    ],
    overrides: [],
    prepayments: [
      {
        id: 1,
        paid_month: addMonths(thisMonth, -3),
        amount: 1_000_000,
        prepay_type: 'shorten',
        target: 'monthly',
        memo: '冬のボーナスから',
      },
    ],
  },
  {
    id: 2,
    member_id: 2,
    account_id: 2,
    label: '住宅ローン（妻）',
    loan_type: 'housing',
    lender: 'さくら銀行',
    original_principal: 20_000_000,
    final_month: '2052-03',
    base_month: loanBase,
    base_balance: 16_000_000,
    base_bonus_balance: 0,
    repayment_method: 'equal_payment',
    rate_type: 'variable',
    five_year_rule: true,
    next_review_month: '2027-04',
    pay_day: 27,
    bonus_month_1: null,
    bonus_month_2: null,
    is_active: true,
    rates: [
      { id: 3, start_month: loanBase, rate: 0.375 },
      { id: 4, start_month: addMonths(thisMonth, -5), rate: 0.475 },
    ],
    overrides: [],
    prepayments: [],
  },
  {
    id: 3,
    member_id: 1,
    account_id: 1,
    label: 'マイカーローン',
    loan_type: 'car',
    lender: 'みどりオートローン',
    original_principal: 3_000_000,
    final_month: addMonths(thisMonth, 30),
    base_month: loanBase,
    base_balance: 1_700_000,
    base_bonus_balance: 0,
    repayment_method: 'equal_payment',
    rate_type: 'fixed',
    five_year_rule: false,
    next_review_month: null,
    pay_day: 27,
    bonus_month_1: null,
    bonus_month_2: null,
    is_active: true,
    rates: [{ id: 5, start_month: loanBase, rate: 2.5 }],
    // 銀行の通知とずれたので上書きした例
    overrides: [
      { id: 1, start_month: addMonths(thisMonth, -2), monthly_amount: 42_320, bonus_amount: null },
    ],
    prepayments: [],
  },
]

// ---- 固定費 ----

const recurrings: Recurring[] = [
  {
    id: 1,
    name: '住宅ローン（夫）',
    amount: null,
    category_id: cat('住宅ローン返済'),
    account_id: 1,
    cycle_months: 1,
    pay_day: 27,
    start_month: '2020-04',
    end_month: null,
    insurance_id: null,
    loan_id: 1,
  },
  {
    id: 2,
    name: '住宅ローン（妻）',
    amount: null,
    category_id: cat('住宅ローン返済'),
    account_id: 2,
    cycle_months: 1,
    pay_day: 27,
    start_month: '2020-04',
    end_month: null,
    insurance_id: null,
    loan_id: 2,
  },
  {
    id: 3,
    name: 'マイカーローン',
    amount: null,
    category_id: cat('カーローン返済'),
    account_id: 1,
    cycle_months: 1,
    pay_day: 27,
    start_month: '2023-10',
    end_month: null,
    insurance_id: null,
    loan_id: 3,
  },
  {
    id: 4,
    name: 'あんしん医療保険',
    amount: 5000,
    category_id: cat('保険料'),
    account_id: 2,
    cycle_months: 1,
    pay_day: 10,
    start_month: '2020-04',
    end_month: null,
    insurance_id: 1,
    loan_id: null,
  },
  {
    id: 5,
    name: 'すくすく学資保険',
    amount: 10000,
    category_id: cat('保険料'),
    account_id: 2,
    cycle_months: 1,
    pay_day: 10,
    start_month: '2021-04',
    end_month: null,
    insurance_id: 2,
    loan_id: null,
  },
  {
    id: 6,
    name: '水道代',
    amount: 6400,
    category_id: cat('水道光熱費'),
    account_id: 2,
    cycle_months: 2,
    pay_day: 20,
    start_month: '2024-01',
    end_month: null,
    insurance_id: null,
    loan_id: null,
  },
  {
    id: 7,
    name: '固定資産税',
    amount: 38000,
    category_id: cat('税金・社会保険'),
    account_id: 1,
    cycle_months: 3,
    pay_day: 31,
    start_month: '2025-04',
    end_month: null,
    insurance_id: null,
    loan_id: null,
  },
]

// ---- 収支：過去12か月分を作る（毎回同じ結果になるよう、決まった順に乱数を出す） ----

function seededRandom(seed: number): () => number {
  let a = seed
  return () => {
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

const random = seededRandom(20261130)
const between = (min: number, max: number) => Math.round((min + random() * (max - min)) / 10) * 10
const pick = <T>(list: T[]): T => list[Math.floor(random() * list.length)]

interface Store {
  payee: string
  category: string
  min: number
  max: number
  memo?: string
}

const stores: Store[] = [
  { payee: 'まるやまスーパー', category: '食費', min: 1500, max: 9000 },
  { payee: 'まるやまスーパー', category: '食費', min: 1500, max: 9000 },
  { payee: 'コンビニ青葉', category: '食費', min: 150, max: 1500 },
  { payee: 'コンビニ青葉', category: '食費', min: 150, max: 1500 },
  { payee: 'ひかりドラッグ', category: '日用品', min: 500, max: 4000 },
  { payee: 'カフェ木もれ日', category: '外食', min: 600, max: 2500 },
  { payee: '回転寿司さかなや', category: '外食', min: 2500, max: 6000 },
  { payee: 'ガソリンスタンド緑', category: '車両費', min: 3000, max: 7000 },
  { payee: 'ベビーショップこもれび', category: '子ども関連', min: 1000, max: 6000 },
  { payee: 'ネット通販モール', category: '日用品', min: 800, max: 8000 },
  { payee: 'そよかぜ書店', category: '趣味・娯楽', min: 800, max: 3000 },
  { payee: 'こもれびクリニック', category: '医療費', min: 1000, max: 4000 },
  {
    payee: 'ETCカード売上',
    category: '交通費',
    min: 50,
    max: 1500,
    memo: '〇〇イリグチ △△リヨウキ',
  },
]

const transactions: Transaction[] = []
let nextTransactionId = 1

function addTransaction(t: Omit<Transaction, 'id'>): void {
  transactions.push({ id: nextTransactionId++, ...t })
}

function oneItem(category: string): TransactionItem[] {
  return [{ category_id: cat(category), amount: null }]
}

for (let offset = -11; offset <= 0; offset++) {
  const month = addMonths(thisMonth, offset)
  const monthNumber = Number(month.slice(5))
  const isPast = (day: number) => dateIn(month, day) <= todayStr

  // 給料（手入力）
  if (isPast(25)) {
    addTransaction({
      date: dateIn(month, 25),
      kind: 'income',
      amount: 320000,
      payee: 'さくら商事',
      account_id: 1,
      card_id: null,
      memo: '',
      source: 'manual',
      items: oneItem('給与'),
    })
    addTransaction({
      date: dateIn(month, 25),
      kind: 'income',
      amount: 180000,
      payee: 'みどり工業',
      account_id: 2,
      card_id: null,
      memo: '',
      source: 'manual',
      items: oneItem('給与'),
    })
  }
  if ((monthNumber === 6 || monthNumber === 12) && isPast(10)) {
    addTransaction({
      date: dateIn(month, 10),
      kind: 'income',
      amount: 500000,
      payee: 'さくら商事',
      account_id: 1,
      card_id: null,
      memo: '夏・冬のボーナス',
      source: 'manual',
      items: oneItem('賞与'),
    })
  }

  // 固定費から自動で記録されたもの
  for (const r of recurrings) {
    const diff =
      (Number(month.slice(0, 4)) - Number(r.start_month.slice(0, 4))) * 12 +
      (monthNumber - Number(r.start_month.slice(5)))
    if (diff < 0 || diff % r.cycle_months !== 0 || !isPast(r.pay_day)) continue
    const loan = loans.find((l) => l.id === r.loan_id)
    addTransaction({
      date: dateIn(month, r.pay_day),
      kind: 'expense',
      // ローンから作った固定費は、その月の返済予定額（F-07）
      amount: loan ? loanPaymentIn(loan, month) : (r.amount ?? 0),
      payee: r.name,
      account_id: r.account_id,
      card_id: null,
      memo: '',
      source: 'recurring',
      items: [{ category_id: r.category_id, amount: null }],
    })
  }

  // 毎月決まった日にカードで払うもの（CSV で取り込んだもの）
  const monthlyCard: [number, string, string, number, number][] = [
    [8, 'あおば電力', '水道光熱費', 6500, 11000],
    [9, 'みどりガス', '水道光熱費', 3500, 7000],
    [28, 'ことりモバイル', '通信費', 4900, 4900],
  ]
  for (const [day, payee, category, min, max] of monthlyCard) {
    if (!isPast(day)) continue
    addTransaction({
      date: dateIn(month, day),
      kind: 'expense',
      amount: between(min, max),
      payee,
      account_id: null,
      card_id: 2,
      memo: '',
      source: 'csv',
      items: oneItem(category),
    })
  }

  // ふだんの買い物（CSV で取り込んだもの）
  const count = 22 + Math.floor(random() * 10)
  for (let i = 0; i < count; i++) {
    const store = pick(stores)
    const day = 1 + Math.floor(random() * 28)
    if (!isPast(day)) continue
    const amount = between(store.min, store.max)
    // スーパーの買い物の一部は、食費と日用品に分ける（F-33 の例）
    const split = store.payee === 'まるやまスーパー' && amount > 4000 && random() < 0.4
    addTransaction({
      date: dateIn(month, day),
      kind: 'expense',
      amount,
      payee: store.payee,
      account_id: null,
      card_id: random() < 0.5 ? 1 : 2,
      memo: store.memo ?? '',
      source: 'csv',
      items: split
        ? [
            { category_id: cat('食費'), amount: null },
            { category_id: cat('日用品'), amount: 1000 },
          ]
        : oneItem(store.category),
    })
  }

  // ときどきある収支
  if (offset === -1) {
    addTransaction({
      date: dateIn(month, 14),
      kind: 'expense',
      amount: -1980,
      payee: 'ネット通販モール',
      account_id: null,
      card_id: 1,
      memo: '返品',
      source: 'csv',
      items: oneItem('日用品'),
    })
  }
  if (offset === -2) {
    addTransaction({
      date: dateIn(month, 18),
      kind: 'income',
      amount: 3500,
      payee: 'フリマアプリ',
      account_id: 2,
      card_id: null,
      memo: 'ベビーカーを売った',
      source: 'manual',
      items: oneItem('臨時収入'),
    })
  }
}

// ---- 月末残高：先月までの11か月分 ----

const balances: Balance[] = []
for (let offset = -11; offset <= -1; offset++) {
  const month = addMonths(thisMonth, offset)
  const step = offset + 11
  balances.push({ account_id: 1, balance_month: month, amount: 1100000 + step * 20000 })
  balances.push({ account_id: 2, balance_month: month, amount: 820000 + step * 8000 })
  balances.push({ account_id: 3, balance_month: month, amount: 2500000 + step * 50000 })
}

// ---- 予算 ----

const budgets: Budget[] = [
  { category_id: cat('食費'), target_month: null, amount: 100000 },
  { category_id: cat('外食'), target_month: null, amount: 20000 },
  { category_id: cat('日用品'), target_month: null, amount: 15000 },
  { category_id: cat('子ども関連'), target_month: null, amount: 20000 },
  { category_id: cat('趣味・娯楽'), target_month: null, amount: 8000 },
  { category_id: cat('車両費'), target_month: null, amount: 15000 },
  { category_id: cat('交通費'), target_month: null, amount: 5000 },
  // 今月だけの金額（毎月の金額より優先される：T-09）
  { category_id: cat('外食'), target_month: thisMonth, amount: 12000 },
]

// ---- 振り分けルール ----

const categoryRules: CategoryRule[] = [
  { id: 1, keyword: 'まるやまスーパー', category_id: cat('食費') },
  { id: 2, keyword: 'コンビニ青葉', category_id: cat('食費') },
  { id: 3, keyword: 'ひかりドラッグ', category_id: cat('日用品') },
  { id: 4, keyword: 'カフェ木もれ日', category_id: cat('外食') },
  { id: 5, keyword: 'ETCカード', category_id: cat('交通費') },
]

/** モックのデータ。画面で変更すると、開いているあいだだけ反映される（保存はしない） */
export const mockDb = reactive({
  members,
  accounts,
  cards,
  categories,
  categoryRules,
  insuranceTypes,
  insurances,
  loans,
  recurrings,
  transactions,
  balances,
  budgets,
})

/** 新しく作るものの番号（本番はデータベースが付ける） */
export function nextId(list: { id: number }[]): number {
  return list.reduce((max, item) => Math.max(max, item.id), 0) + 1
}
