<script setup lang="ts">
// SC-02 収支一覧（F-05、F-06、F-31）
// その月の収支をサーバー（API-01）から受け取り、
// 絞り込み・並べ替え・支出先の合計は、受け取った中で画面が計算する（D-4 2-1）
import { computed, onMounted, ref, watch } from 'vue'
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
  <KakeiboTabs />

  <div class="toolbar">
    <MonthSwitcher />
  </div>
  <div class="toolbar">
    <MemberSwitch />
    <select v-model.number="categoryId" aria-label="費目で絞り込む">
      <option :value="0">費目：すべて</option>
      <option v-for="c in categories" :key="c.id" :value="c.id">{{ c.name }}</option>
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

  <p v-if="loading && !transactions.length" class="sub-text">読み込み中…</p>
  <p v-else-if="loadError" class="field-error" role="alert">{{ loadError }}</p>
  <template v-else-if="rows.length">
    <label class="select-all">
      <input type="checkbox" :checked="allSelected" @change="toggleAll" />
      すべて選ぶ（表示中の {{ rows.length }}件）
    </label>
    <ul class="list">
      <li v-for="t in rows" :key="t.id" class="select-row">
        <label class="row-check">
          <input
            type="checkbox"
            :checked="isSelected(t.id)"
            :aria-label="`${shortDate(t.date)} ${t.payee || '支出先なし'}を選ぶ`"
            @change="toggle(t.id)"
          />
        </label>
        <button type="button" class="list-row" @click="openEdit(t)">
          <span class="row-main">
            <span class="row-top">
              <span class="date">{{ shortDate(t.date) }}</span>
              <span class="payee">{{ t.payee || '（支出先なし）' }}</span>
              <span v-if="t.source !== 'manual'" class="badge">{{ sourceLabels[t.source] }}</span>
            </span>
            <span class="sub-text">{{ categoryText(t) }} ・ {{ t.payment_label }}</span>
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
  <div v-else class="card empty">
    <p>この条件に合う収支はありません。</p>
    <button type="button" class="primary" @click="openNew">＋ 追加する</button>
  </div>

  <div class="bottom-actions">
    <RouterLink to="/transactions/import" class="button csv-link">CSV 取り込み</RouterLink>
  </div>

  <!-- 1件以上選んだら、画面の下に出す（収支を追加する＋ボタンの代わり） -->
  <div v-if="selectedIds.length" class="card selection-bar" role="region" aria-label="選んだ収支">
    <span>{{ selectedIds.length }}件を選択中</span>
    <span class="selection-buttons">
      <button type="button" :disabled="deleting" @click="selectedIds = []">選択をやめる</button>
      <button type="button" class="danger" :disabled="deleting" @click="deleteSelected">
        まとめて削除
      </button>
    </span>
  </div>
  <button v-else type="button" class="fab" aria-label="収支を追加" @click="openNew">＋</button>

  <TransactionFormDialog
    v-if="dialogOpen"
    :transaction="editing"
    @close="dialogOpen = false"
    @saved="onSaved"
  />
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

.select-all {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  min-height: 44px;
  margin-bottom: 4px;
  font-size: 14px;
}

.select-all input,
.row-check input {
  width: 20px;
  height: 20px;
  min-height: auto;
}

.select-row {
  display: flex;
  align-items: stretch;
  border-bottom: 1px solid var(--color-border);
}

.select-row:last-child {
  border-bottom: none;
}

.select-row .list-row {
  flex: 1;
  min-width: 0;
  border-bottom: none;
}

/* チェックボックスは、指で押しやすいよう 44px の幅を取る */
.row-check {
  display: flex;
  align-items: center;
  justify-content: center;
  width: 44px;
  flex-shrink: 0;
  padding-left: 8px;
  cursor: pointer;
}

.selection-bar {
  position: sticky;
  bottom: 16px;
  z-index: 40;
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  margin-top: 16px;
  box-shadow: 0 4px 16px rgb(0 0 0 / 15%);
}

.selection-buttons {
  display: flex;
  gap: 8px;
}

.csv-link {
  display: inline-flex;
  align-items: center;
  text-decoration: none;
}
</style>
