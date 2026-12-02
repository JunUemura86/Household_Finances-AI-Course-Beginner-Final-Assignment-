<script setup lang="ts">
// SC-07 固定費（F-07）：口座から引き落とされる固定費の一覧
import { ref } from 'vue'
import { useRouter } from 'vue-router'
import KakeiboTabs from '@/components/KakeiboTabs.vue'
import { loanPaymentIn, mockDb } from '@/mock/data'
import { accountLabel } from '@/mock/api'
import type { Recurring } from '@/types/models'
import { monthOf, today } from '@/utils/date'
import { formatYen } from '@/utils/format'
import RecurringFormDialog from './RecurringFormDialog.vue'

const router = useRouter()
const dialogOpen = ref(false)
const editing = ref<Recurring | null>(null)

/** 「毎月27日」「毎年4月10日」「3か月ごと 31日」のように表す */
function cycleText(r: Recurring): string {
  const day = r.pay_day >= 31 ? '月末' : `${r.pay_day}日`
  if (r.cycle_months === 1) return `毎月${day}`
  if (r.cycle_months === 12) return `毎年${Number(r.start_month.slice(5))}月${day}`
  return `${r.cycle_months}か月ごと ${day}`
}

function amountText(r: Recurring): string {
  if (r.loan_id) {
    const loan = mockDb.loans.find((l) => l.id === r.loan_id)
    // ローンから作られた固定費は、今月の返済予定額を出す
    return loan ? `${formatYen(loanPaymentIn(loan, monthOf(today())))}（返済予定額）` : '返済予定額'
  }
  return formatYen(r.amount ?? 0)
}

/** 保険・ローンから作られた固定費は、ここでは直せない。その保険・ローンの画面に移る */
function open(r: Recurring): void {
  if (r.insurance_id) {
    void router.push(`/insurances/${r.insurance_id}`)
  } else if (r.loan_id) {
    void router.push(`/loans/${r.loan_id}`)
  } else {
    editing.value = r
    dialogOpen.value = true
  }
}

function openNew(): void {
  editing.value = null
  dialogOpen.value = true
}
</script>

<template>
  <KakeiboTabs />

  <p class="card notice">
    登録した固定費は、支払い日に自動で収支に記録されます。同じ支出を手で入力すると二重になるので気をつけてください。カードで払う固定費は、ここではなく
    CSV の取り込みで記録します。
  </p>

  <ul v-if="mockDb.recurrings.length" class="list">
    <li v-for="r in mockDb.recurrings" :key="r.id">
      <button type="button" class="list-row" @click="open(r)">
        <span class="row-main">
          <span class="row-top">
            {{ r.name }}
            <span v-if="r.insurance_id" class="badge">保険から</span>
            <span v-if="r.loan_id" class="badge">ローンから</span>
          </span>
          <span class="sub-text">{{ cycleText(r) }} ・ {{ accountLabel(r.account_id) }}</span>
        </span>
        <span class="amount">{{ amountText(r) }}</span>
      </button>
    </li>
  </ul>
  <div v-else class="card">まだ固定費がありません。右下の ＋ から追加できます。</div>

  <p class="sub-text hint">
    「保険から」「ローンから」の固定費は、その保険・ローンの画面で直します。
  </p>

  <button type="button" class="fab" aria-label="固定費を追加" @click="openNew">＋</button>

  <RecurringFormDialog v-if="dialogOpen" :recurring="editing" @close="dialogOpen = false" />
</template>

<style scoped>
.notice {
  margin: 0 0 16px;
  background: var(--color-primary-light);
  border-color: var(--color-primary-light);
  font-size: 14px;
}

.row-main {
  display: flex;
  flex-direction: column;
  min-width: 0;
}

.row-top {
  display: flex;
  align-items: center;
  gap: 8px;
}

.amount {
  flex-shrink: 0;
  font-weight: 700;
  text-align: right;
}

.hint {
  margin: 12px 0 88px;
}
</style>
