<script setup lang="ts">
// SC-06 予算（F-12、F-13）：予算と使った金額。予算は家族全体で1つ
import { computed, reactive, ref } from 'vue'
import KakeiboTabs from '@/components/KakeiboTabs.vue'
import MonthSwitcher from '@/components/MonthSwitcher.vue'
import { filters } from '@/components/useFilters'
import { showToast } from '@/components/useToast'
import { mockDb } from '@/mock/data'
import { budgetStatusOf, expenseCategories } from '@/mock/api'
import { formatMonth, formatYen } from '@/utils/format'
import { preventImeEnter } from '@/utils/ime'
import { parseInteger, toHalfWidthNumber } from '@/utils/number'
import { vHalfWidthNumber } from '@/components/halfWidthNumber'

const statuses = computed(() => budgetStatusOf(filters.month))

// ---- 予算の編集（API-09：全部の費目をまとめて保存する） ----
const editing = ref(false)
const form = reactive<Record<number, { monthly: string; monthOnly: string }>>({})
const error = ref('')

function startEdit(): void {
  for (const c of expenseCategories()) {
    const find = (target: string | null) =>
      mockDb.budgets.find((b) => b.category_id === c.id && b.target_month === target)?.amount
    form[c.id] = {
      monthly: String(find(null) ?? ''),
      monthOnly: String(find(filters.month) ?? ''),
    }
  }
  error.value = ''
  editing.value = true
}

/** 空なら null、0 以上の整数ならその数、それ以外は 'error'（全角の数字でも読める） */
const toAmount = (text: string): number | null | 'error' => {
  if (toHalfWidthNumber(text) === '') return null
  const n = parseInteger(text)
  return n !== null && n >= 0 ? n : 'error'
}

function save(): void {
  const next = mockDb.budgets.filter(
    (b) => b.target_month !== null && b.target_month !== filters.month,
  )
  for (const c of expenseCategories()) {
    const monthly = toAmount(form[c.id].monthly)
    const monthOnly = toAmount(form[c.id].monthOnly)
    if (monthly === 'error' || monthOnly === 'error') {
      error.value = `「${c.name}」の金額は数字で入力してください`
      return
    }
    if (monthly !== null) next.push({ category_id: c.id, target_month: null, amount: monthly })
    if (monthOnly !== null)
      next.push({ category_id: c.id, target_month: filters.month, amount: monthOnly })
  }
  mockDb.budgets.splice(0, mockDb.budgets.length, ...next)
  editing.value = false
  showToast('保存しました')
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

  <template v-if="!editing">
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
        <tr v-for="c in expenseCategories()" :key="c.id">
          <td>{{ c.name }}</td>
          <td>
            <input
              v-model="form[c.id].monthly"
              v-half-width-number
              type="text"
              inputmode="numeric"
              :aria-label="`${c.name}の毎月の予算`"
            />
          </td>
          <td>
            <input
              v-model="form[c.id].monthOnly"
              v-half-width-number
              type="text"
              inputmode="numeric"
              :aria-label="`${c.name}のこの月だけの予算`"
            />
          </td>
        </tr>
      </tbody>
    </table>
    <p v-if="error" class="field-error">{{ error }}</p>
    <div class="form-buttons">
      <button type="button" @click="editing = false">やめる</button>
      <button type="submit" class="primary">保存</button>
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
