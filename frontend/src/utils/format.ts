// 表示の形をそろえる小さな関数（D-3 4、NF-09）

/** 金額を「1,234円」の形にする */
export function formatYen(amount: number): string {
  return `${amount.toLocaleString('ja-JP')}円`
}

/** "2026-11-30" を「2026/11/30」の形にする */
export function formatDate(date: string): string {
  return date.replaceAll('-', '/')
}

/** "2026-11" を「2026年11月」の形にする */
export function formatMonth(month: string): string {
  const [year, m] = month.split('-')
  return `${year}年${Number(m)}月`
}
