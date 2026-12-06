<script setup lang="ts">
// SC-02 収支一覧（F-05、F-06、F-31）
// その月の収支をサーバー（API-01）から受け取り、
// 絞り込み・並べ替え・支出先の合計は、受け取った中で画面が計算する（D-4 2-1）
import { computed, onMounted, ref, watch } from 'vue'
import { NAlert, NButton, NCheckbox, NEmpty, NInput, NSelect, NSpin, NTag } from 'naive-ui'
import AppIcon from '@/components/AppIcon.vue'
import KakeiboTabs from '@/components/KakeiboTabs.vue'
import MemberSwitch from '@/components/MemberSwitch.vue'
import MonthSwitcher from '@/components/MonthSwitcher.vue'
import { confirmDialog } from '@/components/useConfirm'
import { filters } from '@/components/useFilters'
import { showToast } from '@/components/useToast'
import { asApiError } from '@/api/client'
import { fetchCategories } from '@/api/settings'
import {
  bulkDeleteTransactions,
  fetchTransactions,
  type TransactionRecord,
} from '@/api/transactions'
import { sourceLabels } from '@/types/codes'
import type { Category } from '@/types/models'
import { monthOf } from '@/utils/date'
import { formatMonth, formatYen } from '@/utils/format'
import TransactionFormDialog from './TransactionFormDialog.vue'

const categoryId = ref(0)
const payeeQuery = ref('')
const sortKey = ref<'date' | 'amount' | 'payee'>('date')

// ---- 読み込み ----
const transactions = ref<TransactionRecord[]>([])
const categories = ref<Category[]>([])
const loading = ref(true)
const loadError = ref('')

// 月・名義を続けて切り替えたときに、古い返事で上書きしないよう、何回目の読み込みかを覚える
let loadCount = 0

async function load(): Promise<void> {
  const count = ++loadCount
  loading.value = true
  try {
    const list = await fetchTransactions(filters.month, filters.memberId)
    if (count !== loadCount) return
    transactions.value = list
    // 消えた収支は、選択からも外す
    selectedIds.value = selectedIds.value.filter((id) => list.some((t) => t.id === id))
    loadError.value = ''
  } catch (e) {
    if (count === loadCount) loadError.value = asApiError(e).message
  } finally {
    if (count === loadCount) loading.value = false
  }
}

watch(() => [filters.month, filters.memberId], load, { immediate: true })

// 費目の絞り込みの選択肢（使用中の費目）
onMounted(async () => {
  try {
    categories.value = await fetchCategories()
  } catch {
    // 読み込めなくても一覧は使える（絞り込みが「すべて」だけになる）
  }
})

// 選択欄（NSelect）の選択肢
const categoryOptions = computed(() => [
  { label: 'すべて', value: 0 },
  ...categories.value.map((c) => ({ label: c.name, value: c.id })),
])
const sortOptions = [
  { label: '日付', value: 'date' },
  { label: '金額', value: 'amount' },
  { label: '支出先', value: 'payee' },
]

const rows = computed(() => {
  const query = payeeQuery.value.trim()
  const list = transactions.value.filter(
    (t) =>
      (categoryId.value === 0 || t.items.some((i) => i.category_id === categoryId.value)) &&
      (query === '' || t.payee.includes(query)),
  )
  const sorters = {
    date: (a: TransactionRecord, b: TransactionRecord) =>
      b.date.localeCompare(a.date) || b.id - a.id,
    amount: (a: TransactionRecord, b: TransactionRecord) => b.amount - a.amount,
    payee: (a: TransactionRecord, b: TransactionRecord) => a.payee.localeCompare(b.payee, 'ja'),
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
const editing = ref<TransactionRecord | null>(null)

function openNew(): void {
  editing.value = null
  dialogOpen.value = true
}

function openEdit(t: TransactionRecord): void {
  editing.value = t
  dialogOpen.value = true
}

// ---- 選んでまとめて消す（API-66） ----
const selectedIds = ref<number[]>([])
const deleting = ref(false)

const isSelected = (id: number) => selectedIds.value.includes(id)

function toggle(id: number): void {
  selectedIds.value = isSelected(id)
    ? selectedIds.value.filter((x) => x !== id)
    : [...selectedIds.value, id]
}

/** 「すべて選ぶ」は、いま表示されている行（絞り込んだ分）だけ */
const allSelected = computed(
  () => rows.value.length > 0 && rows.value.every((t) => isSelected(t.id)),
)

function toggleAll(): void {
  selectedIds.value = allSelected.value ? [] : rows.value.map((t) => t.id)
}

// 月・名義・絞り込みを変えたら、選択を外す（見えていない行を消してしまわないように）
watch(
  () => [filters.month, filters.memberId, categoryId.value, payeeQuery.value],
  () => {
    selectedIds.value = []
  },
)

async function deleteSelected(): Promise<void> {
  const ids = selectedIds.value
  if (!ids.length) return
  const ok = await confirmDialog(`${ids.length}件の収支を消しますか？\n消すと元に戻せません。`, {
    okLabel: '消す',
    danger: true,
  })
  if (!ok) return
  deleting.value = true
  try {
    const result = await bulkDeleteTransactions(ids)
    selectedIds.value = []
    showToast(`${result.deleted_count}件を消しました`)
  } catch (e) {
    showToast(asApiError(e).message)
  } finally {
    deleting.value = false
    await load()
  }
}

/**
 * 保存・削除したら、閉じて一覧を読み込み直す。
 * 保存した収支が、いま見ている月と違う月なら、その月に切り替える（保存したものが見えるように）
 */
function onSaved(date: string | null): void {
  dialogOpen.value = false
  if (date && monthOf(date) !== filters.month) {
    filters.month = monthOf(date) // 月が変わると、一覧は自動で読み込み直す
    showToast(`保存しました（${formatMonth(filters.month)}の一覧に切り替えました）`)
    return
  }
  void load()
}

const shortDate = (date: string) => `${Number(date.slice(5, 7))}/${Number(date.slice(8))}`
const dayOf = (date: string) => String(Number(date.slice(8)))
// "2026-12-05" → "金"（日付の箱に、曜日を小さく出す）
const weekdayOf = (date: string) => '日月火水木金土'[new Date(`${date}T00:00:00`).getDay()]
/**
 * 費目の表示。費目が2つ以上なら、サーバーが計算した費目ごとの金額も出す（内訳）
 * 例：「食費 2,500円・日用品 2,500円」
 */
const categoryText = (t: TransactionRecord) =>
  t.items
    .map((i) =>
      t.items.length > 1 ? `${i.category_name} ${formatYen(i.computed_amount)}` : i.category_name,
    )
    .join('・')
</script>

<template>
  <div class="transactions">
    <KakeiboTabs />

    <!-- 上の段：月の切り替え（左）と CSV 取り込み（右） -->
    <div class="head-row">
      <MonthSwitcher />
      <RouterLink v-slot="{ navigate }" to="/transactions/import" custom>
        <NButton secondary size="large" @click="navigate">
          <template #icon><AppIcon name="upload" /></template>
          CSV 取り込み
        </NButton>
      </RouterLink>
    </div>

    <!-- 絞り込み：名義・費目・支出先・並べ替え -->
    <section class="filter-card" aria-label="絞り込み">
      <MemberSwitch />
      <div class="filter-fields">
        <label class="filter-field">
          <span class="filter-label">費目</span>
          <NSelect
            v-model:value="categoryId"
            :options="categoryOptions"
            size="large"
            class="filter-select"
            aria-label="費目で絞り込む"
          />
        </label>
        <label class="filter-field filter-search">
          <span class="filter-label">支出先</span>
          <NInput
            v-model:value="payeeQuery"
            size="large"
            clearable
            placeholder="支出先で検索"
            :input-props="{ type: 'search', 'aria-label': '支出先で検索' }"
          >
            <template #prefix><AppIcon name="search" :size="18" class="search-icon" /></template>
          </NInput>
        </label>
        <label class="filter-field">
          <span class="filter-label">並べ替え</span>
          <NSelect
            v-model:value="sortKey"
            :options="sortOptions"
            size="large"
            class="filter-select"
            aria-label="並べ替え"
          />
        </label>
      </div>
    </section>

    <!-- 支出先で絞り込んだときの合計（F-31） -->
    <div v-if="payeeTotal" class="payee-total" role="status">
      <span class="payee-total-label">「{{ payeeQuery.trim() }}」の支出の合計</span>
      <span class="payee-total-amount">{{ formatYen(payeeTotal.amount) }}</span>
      <NTag round size="small" :bordered="false">{{ payeeTotal.count }}件</NTag>
    </div>

    <NAlert v-if="loadError" type="error" class="alert" role="alert">{{ loadError }}</NAlert>

    <section class="list-card" aria-label="収支の一覧">
      <div v-if="loading && !transactions.length" class="loading">
        <NSpin size="small" />
        <span>読み込み中…</span>
      </div>
      <template v-else-if="!loadError && rows.length">
        <div class="list-head">
          <NCheckbox
            :checked="allSelected"
            size="large"
            class="select-all"
            @update:checked="toggleAll"
          >
            すべて選ぶ
          </NCheckbox>
          <span class="count">表示中 {{ rows.length }}件</span>
        </div>
        <ul class="tx-list">
          <li v-for="t in rows" :key="t.id" class="tx-item" :class="{ selected: isSelected(t.id) }">
            <!-- チェックボックスは、指で押しやすいよう 44px の幅を取る -->
            <NCheckbox
              :checked="isSelected(t.id)"
              size="large"
              class="row-check"
              :aria-label="`${shortDate(t.date)} ${t.payee || '支出先なし'}を選ぶ`"
              @update:checked="toggle(t.id)"
            />
            <button type="button" class="tx-row" @click="openEdit(t)">
              <span class="date-box" :aria-label="shortDate(t.date)">
                <span class="date-day">{{ dayOf(t.date) }}</span>
                <span class="date-week">{{ weekdayOf(t.date) }}</span>
              </span>
              <span class="tx-main">
                <span class="tx-top">
                  <span class="payee">{{ t.payee || '（支出先なし）' }}</span>
                  <NTag
                    v-if="t.source !== 'manual'"
                    size="small"
                    round
                    :bordered="false"
                    type="info"
                    class="source-tag"
                    >{{ sourceLabels[t.source] }}</NTag
                  >
                </span>
                <span class="tx-sub">{{ categoryText(t) }} ・ {{ t.payment_label }}</span>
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
      </template>
      <div v-else-if="!loadError" class="empty">
        <NEmpty description="この条件に合う収支はありません。">
          <template #extra>
            <NButton type="primary" size="large" @click="openNew">
              <template #icon><AppIcon name="plus" /></template>
              追加する
            </NButton>
          </template>
        </NEmpty>
      </div>
    </section>

    <!-- 1件以上選んだら、画面の下に出す（収支を追加する＋ボタンの代わり） -->
    <div v-if="selectedIds.length" class="selection-bar" role="region" aria-label="選んだ収支">
      <span class="selection-count">{{ selectedIds.length }}件を選択中</span>
      <span class="selection-buttons">
        <NButton size="large" ghost color="#ffffff" :disabled="deleting" @click="selectedIds = []">
          選択をやめる
        </NButton>
        <NButton type="error" size="large" :loading="deleting" @click="deleteSelected">
          まとめて削除
        </NButton>
      </span>
    </div>
    <button v-else type="button" class="fab" aria-label="収支を追加" @click="openNew">
      <AppIcon name="plus" :size="28" />
    </button>

    <TransactionFormDialog
      v-if="dialogOpen"
      :transaction="editing"
      @close="dialogOpen = false"
      @saved="onSaved"
    />
  </div>
</template>

<style scoped>
.transactions {
  font-variant-numeric: tabular-nums; /* 数字の幅をそろえて、金額の桁が縦にそろうようにする */
  padding-bottom: 88px; /* 右下の＋ボタンに、いちばん下の行が隠れないように */
}

/* ---- 上の段 ---- */
.head-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  margin-bottom: 16px;
}

/* ---- カード（ホームと同じ見た目） ---- */
.filter-card,
.list-card {
  border: 1px solid #e6eaf0;
  border-radius: 14px;
  background: #fff;
  box-shadow:
    0 1px 2px rgba(16, 24, 40, 0.04),
    0 4px 12px rgba(16, 24, 40, 0.06);
}

/* ---- 絞り込み ---- */
.filter-card {
  display: flex;
  flex-direction: column;
  gap: 14px;
  padding: 16px 20px;
  margin-bottom: 16px;
}

.filter-fields {
  display: grid;
  gap: 12px;
}

.filter-field {
  display: flex;
  flex-direction: column;
  gap: 4px;
  min-width: 0;
}

.filter-label {
  color: var(--color-sub);
  font-size: 13px;
  font-weight: 600;
}

.search-icon {
  color: var(--color-sub);
}

/* PC：費目・支出先・並べ替えを横に並べる（支出先を広めに） */
@media (min-width: 768px) {
  .filter-fields {
    grid-template-columns: 200px 1fr 160px;
  }
}

/* ---- 支出先の合計 ---- */
.payee-total {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px 12px;
  padding: 14px 20px;
  margin-bottom: 16px;
  border-radius: 14px;
  background: linear-gradient(135deg, #2f5d8a 0%, #1f3f63 100%);
  color: #fff;
}

.payee-total-label {
  font-size: 14px;
  opacity: 0.85;
}

.payee-total-amount {
  font-size: 22px;
  font-weight: 700;
}

.alert {
  margin-bottom: 16px;
}

/* ---- 一覧 ---- */
.list-card {
  overflow: hidden;
}

.loading {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 8px;
  padding: 32px;
  color: var(--color-sub);
}

.list-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  min-height: 48px;
  padding: 0 20px 0 0;
  border-bottom: 1px solid #e6eaf0;
  background: #f8fafc;
}

.select-all {
  align-self: stretch;
  align-items: center;
  padding-left: 12px;
  font-size: 14px;
}

.count {
  color: var(--color-sub);
  font-size: 13px;
}

.tx-list {
  margin: 0;
  padding: 0;
  list-style: none;
}

.tx-item {
  display: flex;
  align-items: stretch;
  border-bottom: 1px solid #eef1f5;
  transition: background-color 0.15s;
}

.tx-item:last-child {
  border-bottom: none;
}

.tx-item:hover {
  background: #f8fafc;
}

.tx-item.selected {
  background: var(--color-primary-light);
}

/* チェックボックスは、指で押しやすいよう 44px の幅を取る */
.row-check {
  flex: none;
  align-items: center;
  justify-content: center;
  width: 44px;
  padding-left: 8px;
}

.tx-row {
  display: flex;
  flex: 1;
  align-items: center;
  gap: 14px;
  min-width: 0;
  min-height: 64px;
  padding: 10px 20px 10px 8px;
  border: none;
  border-radius: 0;
  background: none;
  color: inherit;
  text-align: left;
}

/* 日付の箱（日にちを大きく、曜日を小さく） */
.date-box {
  display: flex;
  flex: none;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  width: 42px;
  height: 42px;
  border-radius: 10px;
  background: #f1f4f8;
  line-height: 1.1;
}

.date-day {
  font-size: 17px;
  font-weight: 700;
}

.date-week {
  color: var(--color-sub);
  font-size: 11px;
}

.tx-main {
  display: flex;
  flex: 1;
  flex-direction: column;
  gap: 2px;
  min-width: 0;
}

.tx-top {
  display: flex;
  align-items: center;
  gap: 8px;
  min-width: 0;
}

.payee {
  overflow: hidden;
  font-weight: 600;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.source-tag {
  flex: none;
}

.tx-sub {
  overflow: hidden;
  color: var(--color-sub);
  font-size: 13px;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.amount {
  flex: none;
  font-size: 17px;
  font-weight: 700;
}

.empty {
  padding: 40px 16px;
}

/* ---- 選んだときの帯（画面の下に張り付く） ---- */
.selection-bar {
  position: sticky;
  bottom: 16px;
  z-index: 40;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 8px 12px;
  margin-top: 16px;
  padding: 12px 16px 12px 20px;
  border-radius: 14px;
  background: #1f3f63;
  color: #fff;
  box-shadow: 0 8px 24px rgba(16, 24, 40, 0.25);
}

.selection-count {
  font-weight: 700;
}

.selection-buttons {
  display: flex;
  gap: 8px;
}

/* ---- 右下の＋ボタン ---- */
.fab {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  box-shadow: 0 6px 16px rgba(47, 93, 138, 0.4);
  transition:
    transform 0.15s,
    background-color 0.15s;
}

.fab:hover {
  background: var(--color-primary-dark);
  transform: translateY(-2px);
}
</style>
