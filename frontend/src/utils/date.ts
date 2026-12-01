// 日付の小さな関数（日付は "2026-11-30"、年月は "2026-11" の形で扱う）

/** Date を "2026-11-30" の形にする */
export function toDateString(date: Date): string {
  const y = date.getFullYear()
  const m = String(date.getMonth() + 1).padStart(2, '0')
  const d = String(date.getDate()).padStart(2, '0')
  return `${y}-${m}-${d}`
}

/** 今日の日付 */
export function today(): string {
  return toDateString(new Date())
}

/** 日付から年月を取り出す */
export function monthOf(date: string): string {
  return date.slice(0, 7)
}

/** 年月に n か月を足す（n がマイナスなら引く） */
export function addMonths(month: string, n: number): string {
  const [y, m] = month.split('-').map(Number)
  const date = new Date(y, m - 1 + n, 1)
  return toDateString(date).slice(0, 7)
}

/** その月の最後の日（28〜31） */
export function lastDayOf(month: string): number {
  const [y, m] = month.split('-').map(Number)
  return new Date(y, m, 0).getDate()
}

/** 年月と日から日付を作る。その月にない日（2月31日など）は月末にする（D-6 2-1） */
export function dateIn(month: string, day: number): string {
  const d = Math.min(day, lastDayOf(month))
  return `${month}-${String(d).padStart(2, '0')}`
}

/** 今日から、その日まであと何日か */
export function daysUntil(date: string): number {
  const [y, m, d] = date.split('-').map(Number)
  const target = new Date(y, m - 1, d)
  const now = new Date()
  const start = new Date(now.getFullYear(), now.getMonth(), now.getDate())
  return Math.round((target.getTime() - start.getTime()) / 86_400_000)
}

/** 日付に n 日を足す */
export function addDays(date: string, n: number): string {
  const [y, m, d] = date.split('-').map(Number)
  return toDateString(new Date(y, m - 1, d + n))
}
