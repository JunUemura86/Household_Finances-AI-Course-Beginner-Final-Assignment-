// コードと日本語の対応（D-5 2-1、D-7 2-5）
// 画面に出す日本語は、ここ1か所にまとめる

export const kindLabels = { income: '収入', expense: '支出' } as const
export type Kind = keyof typeof kindLabels

export const sourceLabels = { manual: '手入力', csv: 'CSV', recurring: '固定費' } as const
export type Source = keyof typeof sourceLabels

export const companyLabels = { rakuten: '楽天カード' } as const
export type Company = keyof typeof companyLabels

export const notifyTypeLabels = { renewal: '更新日', maturity: '満期日' } as const
export type NotifyType = keyof typeof notifyTypeLabels

export const loanTypeLabels = { housing: '住宅', car: '自動車', other: 'その他' } as const
export type LoanType = keyof typeof loanTypeLabels

export const repaymentMethodLabels = {
  equal_payment: '元利均等',
  equal_principal: '元金均等',
} as const
export type RepaymentMethod = keyof typeof repaymentMethodLabels

export const rateTypeLabels = { fixed: '固定', variable: '変動' } as const
export type RateType = keyof typeof rateTypeLabels

export const prepayTypeLabels = { shorten: '期間短縮型', reduce: '返済額軽減型' } as const
export type PrepayType = keyof typeof prepayTypeLabels

export const prepayTargetLabels = { monthly: '毎月分', bonus: 'ボーナス分' } as const
export type PrepayTarget = keyof typeof prepayTargetLabels
