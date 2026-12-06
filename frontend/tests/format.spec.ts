// 表示の形（D-8 2-5、NF-09）とコードの日本語表示（D-7 2-5）のテスト
import { formatDate, formatMonth, formatYen } from '@/utils/format'
import { kindLabels, notifyTypeLabels, prepayTypeLabels, sourceLabels } from '@/types/codes'

describe('金額の表示（formatYen）', () => {
  test('3桁ごとにカンマを入れ、「円」を付ける', () => {
    expect(formatYen(1234)).toBe('1,234円')
    expect(formatYen(48121486)).toBe('48,121,486円')
  })

  test('0円とマイナス（返金など）も同じ形', () => {
    expect(formatYen(0)).toBe('0円')
    expect(formatYen(-1980)).toBe('-1,980円')
  })
})

describe('日付・年月の表示', () => {
  test('日付は「2026/11/30」、年月は「2026年11月」', () => {
    expect(formatDate('2026-11-30')).toBe('2026/11/30')
    expect(formatMonth('2026-01')).toBe('2026年1月')
  })
})

describe('コードの日本語表示', () => {
  test('API で受け渡すコードが、画面では日本語になる', () => {
    expect(kindLabels.expense).toBe('支出')
    expect(kindLabels.income).toBe('収入')
    expect(sourceLabels.csv).toBe('CSV')
    expect(sourceLabels.recurring).toBe('固定費')
    expect(notifyTypeLabels.renewal).toBe('更新日')
    expect(prepayTypeLabels.shorten).toBe('期間短縮型')
  })
})
