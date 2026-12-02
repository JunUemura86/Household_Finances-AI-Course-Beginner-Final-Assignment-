// 画面モック用の、ローンの簡単な計算
// 本番の計算（D-6 4：LoanScheduleCalculator）をおおまかにまねたもの。ボーナス返済は計算しない
import type { Loan, LoanPrepayment, ScheduleRow } from '@/types/models'
import { addMonths } from '@/utils/date'

/** from から to まで何か月あるか（同じ月なら 0） */
export function monthsBetween(from: string, to: string): number {
  const [y1, m1] = from.split('-').map(Number)
  const [y2, m2] = to.split('-').map(Number)
  return (y2 - y1) * 12 + (m2 - m1)
}

/** その月に使う金利（その月より前で、いちばん新しい変更） */
export function rateAt(loan: Loan, month: string): number {
  const rates = [...loan.rates]
    .filter((r) => r.start_month <= month)
    .sort((a, b) => a.start_month.localeCompare(b.start_month))
  return rates.at(-1)?.rate ?? loan.rates[0]?.rate ?? 0
}

/**
 * 返済予定表を作る。extra には試算用の「仮の繰上返済」を渡せる（D-6 4-7）
 * - 利息は1円未満を切り捨て、最終回で残りを全部払う（D-6 4-3）
 * - 返済額は「一番新しいきっかけ」で決まり直す（D-6 4-4）
 */
export function buildSchedule(loan: Loan, extra: LoanPrepayment[] = []): ScheduleRow[] {
  const rows: ScheduleRow[] = []
  const prepayments = [...loan.prepayments, ...extra].filter((p) => p.target === 'monthly')
  const useFiveYearRule =
    loan.five_year_rule &&
    loan.rate_type === 'variable' &&
    loan.repayment_method === 'equal_payment'

  let balance = loan.base_balance
  let unpaid = 0
  let payment = 0
  let overridden = false
  let recalcNext = true
  let lastRate: number | null = null
  let month = addMonths(loan.base_month, 1)
  // 期間短縮型の繰上返済をすると、最終月が早まる
  let finalMonth = loan.final_month

  for (let guard = 0; balance > 0 && guard < 720; guard++) {
    const remaining = Math.max(1, monthsBetween(month, finalMonth) + 1)
    const rate = rateAt(loan, month)
    const i = rate / 100 / 12
    const calcPayment = () =>
      i === 0
        ? Math.floor(balance / remaining)
        : Math.floor((balance * i) / (1 - Math.pow(1 + i, -remaining)))

    // ---- 返済額が決まり直すきっかけ ----
    const rateChanged = lastRate !== null && rate !== lastRate
    const isReviewMonth =
      useFiveYearRule &&
      loan.next_review_month !== null &&
      monthsBetween(loan.next_review_month, month) >= 0 &&
      monthsBetween(loan.next_review_month, month) % 60 === 0
    if (recalcNext || (rateChanged && !useFiveYearRule)) {
      payment = calcPayment()
      overridden = false
    } else if (isReviewMonth) {
      // 5年ごとの見直し。前の返済額の1.25倍まで（125%ルール）
      payment = Math.min(calcPayment(), Math.floor(payment * 1.25))
      overridden = false
    }
    const override = loan.overrides.find((o) => o.start_month === month)
    if (override) {
      payment = override.monthly_amount
      overridden = true
    }
    recalcNext = false
    lastRate = rate

    // ---- その月の返済 ----
    const interest = Math.floor(balance * i)
    let principal: number
    let pay: number
    if (loan.repayment_method === 'equal_principal' && !overridden) {
      principal = Math.floor(balance / remaining)
      pay = principal + interest
    } else {
      pay = payment
      const due = interest + unpaid
      if (pay >= due) {
        principal = pay - due
        unpaid = 0
      } else {
        // 利息が返済額を超えたら、払いきれない分は未払利息として持ち越す（D-6 4-5）
        principal = 0
        unpaid = due - pay
      }
    }
    if (remaining === 1 || principal >= balance) {
      pay = balance + interest + unpaid
      principal = balance
      unpaid = 0
    }
    balance -= principal

    // ---- 繰上返済（その月の返済のあと） ----
    for (const p of prepayments.filter((x) => x.paid_month === month)) {
      balance -= Math.min(p.amount, balance)
      if (p.prepay_type === 'reduce') {
        recalcNext = true
      } else if (balance > 0 && pay > 0) {
        // 期間短縮型：今の返済額のままで、あと何回で返し終わるかを数え、最終月を早める
        const months =
          i === 0
            ? Math.ceil(balance / pay)
            : Math.ceil(-Math.log(1 - (balance * i) / pay) / Math.log(1 + i))
        if (Number.isFinite(months)) finalMonth = addMonths(month, months)
      }
    }

    rows.push({
      month,
      rate,
      payment: pay,
      principal,
      interest,
      unpaid_interest: unpaid,
      balance,
      is_bonus_month: false,
      is_overridden: overridden,
    })
    month = addMonths(month, 1)
  }
  return rows
}
