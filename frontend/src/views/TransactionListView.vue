<script setup lang="ts">
// SC-02 収支一覧（F-05、F-06、F-31）
// 絞り込み・並べ替え・支出先の合計は、受け取ったその月の収支から画面で計算する（D-4 2-1）
import { computed, ref } from 'vue'
import KakeiboTabs from '@/components/KakeiboTabs.vue'
import MemberSwitch from '@/components/MemberSwitch.vue'
import MonthSwitcher from '@/components/MonthSwitcher.vue'
import { filters } from '@/components/useFilters'
import { mockDb } from '@/mock/data'
import { computeItems, paymentLabel, transactionsOf } from '@/mock/api'
import { sourceLabels } from '@/types/codes'
import type { Transaction } from '@/types/models'
import { formatYen } from '@/utils/format'
import TransactionFormDialog from './TransactionFormDialog.vue'

const categoryId = ref(0)
const payeeQuery = ref('')
const sortKey = ref<'date' | 'amount' | 'payee'>('date')

const rows = computed(() => {
  const query = payeeQuery.value.trim()
  const list = transactionsOf(filters.month, filters.memberId).filter(
    (t) =>
      (categoryId.value === 0 || t.items.some((i) => i.category_id === categoryId.value)) &&
      (query === '' || t.payee.includes(query)),
  )
  const sorters = {
    date: (a: Transaction, b: Transaction) => b.date.localeCompare(a.date) || b.id - a.id,
    amount: (a: Transaction, b: Transaction) => b.amount - a.amount,
    payee: (a: Transaction, b: Transaction) => a.payee.localeCompare(b.payee, 'ja'),
  }
  return [...list].sort(sorters[sortKey.value])
})

// 支出先で絞り込んだときの合計（F-31）
const payeeTotal = computed(() => {
  if (payeeQuery.value.trim() === '') return null
  const expenses = rows.value.filter((t) => t.kind === 'expense')
  return { amount: expenses.reduce((s, t) => s + t.amount, 0), count: expenses.length }
})

// 一覧の上に重ねる入力・編集の枠（SC-03）
const dialogOpen = ref(false)
const editing = ref<Transaction | null>(null)

function openNew(): void {
  editing.value = null
  dialogOpen.value = true
}

function openEdit(t: Transaction): void {
  editing.value = t
  dialogOpen.value = true
}

const shortDate = (date: string) => `${Number(date.slice(5, 7))}/${Number(date.slice(8))}`
const categoryText = (t: Transaction) =>
  computeItems(t)
    .map((i) => i.category_name)
    .join('・')
</script>

<template>
  <KakeiboTabs />

  <div class="toolbar">
    <MonthSwitcher />
  </div>
  <div class="toolbar">
    <MemberSwitch />
    <select v-model.number="categoryId" aria-label="費目で絞り込む">
      <option :value="0">費目：すべて</option>
      <option v-for="c in mockDb.categories" :key="c.id" :value="c.id">{{ c.name }}</option>
    </select>
    <input
      v-model="payeeQuery"
      type="search"
      placeholder="支出先で検索"
      aria-label="支出先で検索"
    />
    <label class="sort">
      並べ替え
      <select v-model="sortKey">
        <option value="date">日付</option>
        <option value="amount">金額</option>
        <option value="payee">支出先</option>
      </select>
    </label>
  </div>

  <div v-if="payeeTotal" class="card payee-total">
    「{{ payeeQuery.trim() }}」の合計 <strong>{{ formatYen(payeeTotal.amount) }}</strong>（{{
      payeeTotal.count
    }}件）
  </div>

  <ul v-if="rows.length" class="list">
    <li v-for="t in rows" :key="t.id">
      <button type="button" class="list-row" @click="openEdit(t)">
        <span class="row-main">
          <span class="row-top">
            <span class="date">{{ shortDate(t.date) }}</span>
            <span class="payee">{{ t.payee || '（支出先なし）' }}</span>
            <span v-if="t.source !== 'manual'" class="badge">{{ sourceLabels[t.source] }}</span>
          </span>
          <span class="sub-text">{{ categoryText(t) }} ・ {{ paymentLabel(t) }}</span>
        </span>
        <span
          class="amount"
          :class="{
            income: t.kind === 'income',
            'danger-text': t.kind === 'expense' && t.amount < 0,
          }"
        >
          {{ t.kind === 'income' ? '+' : '' }}{{ formatYen(t.amount) }}
        </span>
      </button>
    </li>
  </ul>
  <div v-else class="card empty">
    <p>この条件に合う収支はありません。</p>
    <button type="button" class="primary" @click="openNew">＋ 追加する</button>
  </div>

  <div class="bottom-actions">
    <RouterLink to="/transactions/import" class="button csv-link">CSV 取り込み</RouterLink>
  </div>

  <button type="button" class="fab" aria-label="収支を追加" @click="openNew">＋</button>

  <TransactionFormDialog v-if="dialogOpen" :transaction="editing" @close="dialogOpen = false" />
</template>

<style scoped>
.sort {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  font-size: 14px;
}

.payee-total {
  margin-bottom: 12px;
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

.date {
  color: var(--color-sub);
  font-size: 14px;
  min-width: 40px;
}

.payee {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.amount {
  flex-shrink: 0;
  font-weight: 700;
}

.empty {
  text-align: center;
}

.bottom-actions {
  margin: 16px 0 88px;
}

.csv-link {
  display: inline-flex;
  align-items: center;
  text-decoration: none;
}
</style>
