// 画面モック用の作り物のデータ（docs/design/README.md「この後の進め方」）
// 銀行名・お店・金額はすべて架空。本番では api/ からサーバーのデータを受け取る形に置き換える
import { reactive } from 'vue'
import type { Account, Card, Category, InsuranceType, Member } from '@/types/models'

const members: Member[] = [
  { id: 1, name: '夫' },
  { id: 2, name: '妻' },
]

const accounts: Account[] = [
  { id: 1, member_id: 1, bank_name: 'さくら銀行', label: '給与口座' },
  { id: 2, member_id: 2, bank_name: 'みどり銀行', label: '生活費口座' },
  { id: 3, member_id: 2, bank_name: 'あおぞら信金', label: '貯金口座' },
]

const cards: Card[] = [
  { id: 1, member_id: 1, company: 'rakuten', label: '夫の楽天カード', debit_account_id: 1 },
  { id: 2, member_id: 2, company: 'rakuten', label: '妻の楽天カード', debit_account_id: 2 },
]

// 最初から用意しておく費目（要件定義書 ③-5）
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
  ...expenseNames.map((name, i) => ({ id: i + 1, name, kind: 'expense' as const })),
  ...incomeNames.map((name, i) => ({ id: 21 + i, name, kind: 'income' as const })),
]

// 最初から用意しておく保険の種類（要件定義書 ③-5）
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
].map((name, i) => ({ id: i + 1, name }))

/** モックのデータ。画面で変更すると、開いているあいだだけ反映される（保存はしない） */
export const mockDb = reactive({
  members,
  accounts,
  cards,
  categories,
  insuranceTypes,
})
