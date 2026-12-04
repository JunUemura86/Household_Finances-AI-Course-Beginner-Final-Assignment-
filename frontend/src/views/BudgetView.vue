<script setup lang="ts">
// SC-06 予算（F-12、F-13、D-4 2-4）：予算と使った金額。予算は家族全体で1つ
// 予算と使った金額はサーバー（API-08）から受け取り、使った割合だけ画面で計算する
import { computed, reactive, ref, watch } from 'vue'
import KakeiboTabs from '@/components/KakeiboTabs.vue'
import MonthSwitcher from '@/components/MonthSwitcher.vue'
import { filters } from '@/components/useFilters'
import { showToast } from '@/components/useToast'
import { asApiError } from '@/api/client'
import { fetchBudgets, saveBudgets, type BudgetRow } from '@/api/budgets'
import { formatMonth, formatYen } from '@/utils/format'
import { preventImeEnter } from '@/utils/ime'
import { parseInteger } from '@/utils/number'
import { vHalfWidthNumber } from '@/components/halfWidthNumber'

// ---- 読み込み ----
const rows = ref<BudgetRow[]>([])
const loading = ref(true)
const loadError = ref('')
// 月を続けて切り替えたときに、古い返事で上書きしないよう、何回目の読み込みかを覚える
let loadCount = 0

async function load(): Promise<void> {
  const count = ++loadCount
  loading.value = true
  try {
    const list = await fetchBudgets(filters.month)
    if (count !== loadCount) return
    rows.value = list
    loadError.value = ''
  } catch (e) {
    if (count === loadCount) loadError.value = asApiError(e).message
  } finally {
    if (count === loadCount) loading.value = false
  }
}

watch(
  () => filters.month,
  () => {
    editing.value = false // 編集の途中で月を変えたら、編集をやめる（別の月の予算を保存しないように）
    void load()
  },
)
void load()

/** 予算を決めている費目の、予算・使った金額・使った割合 */
const statuses = computed(() =>
  rows.value
    .filter((r): r is BudgetRow & { budget: number } => r.budget !== null)
    .map((r) => ({ ...r, rate: r.budget > 0 ? Math.round((r.spent / r.budget) * 100) : 0 })),
)

// ---- 予算の編集（API-09：全部の費目をまとめて保存する） ----
const editing = ref(false)
const form = reactive<Record<number, { monthly: string; monthOnly: string }>>({})
const error = ref('')
// 保存の途中は、ボタンを押せないようにする（二重に保存しないため）
const sending = ref(false)

function startEdit(): void {
  for (const r of rows.value) {
    form[r.category_id] = {
      monthly: r.monthly === null ? '' : String(r.monthly),
      monthOnly: r.month_only === null ? '' : String(r.month_only),
    }
  }
  error.value = ''
  editing.value = true
}

/** 空なら null、数として読めればその数、読めなければ入力した文字のまま（サーバーに間違いを返してもらう） */
const toAmount = (text: string): number | string | null =>
  parseInteger(text) ?? (text.trim() || null)

async function save(): Promise<void> {
  sending.value = true
  try {
    rows.value = await saveBudgets(
      filters.month,
      rows.value.map((r) => ({
        category_id: r.category_id,
        monthly: toAmount(form[r.category_id].monthly),
        month_only: toAmount(form[r.category_id].monthOnly),
      })),
    )
    editing.value = false
    showToast('保存しました')
  } catch (e) {
    error.value = asApiError(e).message
  } finally {
    sending.value = false
  }
}
</script>

<template>
  <KakeiboTabs />

  <div class="toolbar">
    <MonthSwitcher />
  </div>

  <p class="card budget-help">
    予算は、<strong>毎月同じ金額</strong>が自動で使われます（一度決めれば、月ごとに入れ直す必要はありません）。特定の月だけ変えたいときは、「予算を編集」で<strong>「この月だけ」</strong>に金額を入れます。
  </p>

  <p v-if="loading && !rows.length" class="sub-text">読み込み中…</p>
  <p v-else-if="loadError" class="field-error" role="alert">{{ loadError }}</p>

  <template v-else-if="!editing">
    <ul v-if="statuses.length" class="list budgets">
      <li v-for="s in statuses" :key="s.category_id" class="budget">
        <div class="budget-top">
          <strong>{{ s.name }}</strong>
          <span>{{ formatYen(s.spent) }} / {{ formatYen(s.budget) }}</span>
        </div>
        <div
          class="bar"
          role="progressbar"
          :aria-valuenow="s.rate"
          aria-valuemin="0"
          aria-valuemax="100"
          :aria-label="`${s.name}の予算の使用率`"
        >
          <div
            class="bar-fill"
            :class="{ over: s.rate > 100 }"
            :style="{ width: `${Math.min(s.rate, 100)}%` }"
          />
        </div>
        <div class="budget-bottom sub-text">
          <span>
            {{ s.rate }}%
            <span v-if="s.month_only !== null" class="badge">この月だけの金額</span>
          </span>
          <span v-if="s.spent > s.budget" class="danger-text"
            >{{ formatYen(s.spent - s.budget) }} 超過</span
          >
          <span v-else>残り {{ formatYen(s.budget - s.spent) }}</span>
        </div>
      </li>
    </ul>
    <div v-else class="card">予算はまだ決めていません。「予算を編集」から決められます。</div>
    <div class="actions">
      <button type="button" class="primary" @click="startEdit">予算を編集</button>
    </div>
  </template>

  <form v-else class="card" novalidate @submit.prevent="save" @keydown.enter="preventImeEnter">
    <h2 class="edit-title">予算を編集（{{ formatMonth(filters.month) }}）</h2>
    <p class="sub-text">
      ふだんは「毎月」の列だけ入れれば十分です。「この月だけ」に入れると、{{
        formatMonth(filters.month)
      }}だけはその金額が「毎月」の金額の代わりに使われます。空にすると、その予算はなくなります。
    </p>
    <table class="edit-table">
      <thead>
        <tr>
          <th>費目</th>
          <th>毎月（円）</th>
          <th>この月だけ（円）</th>
        </tr>
      </thead>
      <tbody>
        <tr v-for="c in rows" :key="c.category_id">
          <td>{{ c.name }}</td>
          <td>
            <input
              v-model="form[c.category_id].monthly"
              v-half-width-number
              type="text"
              inputmode="numeric"
              :aria-label="`${c.name}の毎月の予算`"
            />
          </td>
          <td>
            <input
              v-model="form[c.category_id].monthOnly"
              v-half-width-number
              type="text"
              inputmode="numeric"
              :aria-label="`${c.name}のこの月だけの予算`"
            />
          </td>
        </tr>
      </tbody>
    </table>
    <p v-if="error" class="field-error" role="alert">{{ error }}</p>
    <div class="form-buttons">
      <button type="button" :disabled="sending" @click="editing = false">やめる</button>
      <button type="submit" class="primary" :disabled="sending">保存</button>
    </div>
  </form>
</template>

<style scoped>
.budget {
  padding: 12px 16px;
  border-bottom: 1px solid var(--color-border);
}

.budget:last-child {
  border-bottom: none;
}

.budget-top,
.budget-bottom {
  display: flex;
  justify-content: space-between;
  gap: 8px;
}

.bar {
  height: 10px;
  margin: 6px 0;
  border-radius: 5px;
  background: var(--color-bg);
  overflow: hidden;
}

.bar-fill {
  height: 100%;
  border-radius: 5px;
  background: var(--color-primary);
}

.bar-fill.over {
  background: var(--color-danger);
}

.actions {
  display: flex;
  justify-content: flex-end;
  margin-top: 16px;
}

.budget-help {
  margin: 0 0 16px;
  background: var(--color-primary-light);
  border-color: var(--color-primary-light);
  font-size: 14px;
}

.edit-title {
  margin: 0 0 8px;
  font-size: 18px;
}

.edit-table {
  width: 100%;
  border-collapse: collapse;
}

.edit-table th {
  font-size: 14px;
  text-align: left;
}

.edit-table td {
  padding: 4px 4px 4px 0;
}

.edit-table input {
  width: 100%;
  min-width: 0;
}
</style>
