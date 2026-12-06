<script setup lang="ts">
// SC-06 予算（F-12、F-13、D-4 2-4）：予算と使った金額。予算は家族全体で1つ
// 予算と使った金額はサーバー（API-08）から受け取り、使った割合だけ画面で計算する
import { computed, reactive, ref, watch } from 'vue'
import { NAlert, NButton, NEmpty, NInput, NProgress, NSpin, NTag } from 'naive-ui'
import AppIcon from '@/components/AppIcon.vue'
import KakeiboTabs from '@/components/KakeiboTabs.vue'
import MonthSwitcher from '@/components/MonthSwitcher.vue'
import { filters } from '@/components/useFilters'
import { showToast } from '@/components/useToast'
import { asApiError } from '@/api/client'
import { fetchBudgets, saveBudgets, type BudgetRow } from '@/api/budgets'
import { formatMonth, formatYen } from '@/utils/format'
import { preventImeEnter } from '@/utils/ime'
import { parseInteger, toHalfWidthNumber } from '@/utils/number'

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

/** 上の帯に出す、予算を決めている費目の合計 */
const total = computed(() => {
  const budget = statuses.value.reduce((sum, r) => sum + r.budget, 0)
  const spent = statuses.value.reduce((sum, r) => sum + r.spent, 0)
  return { budget, spent, rate: budget > 0 ? Math.round((spent / budget) * 100) : 0 }
})

// 使った割合で色を変える：80% までは青、100% までは黄色、超えたら赤（ホームと同じ）
const budgetStatus = (rate: number) =>
  rate > 100 ? 'error' : rate > 80 ? 'warning' : ('default' as const)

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

/** 欄から離れたときに、全角の数字を半角に書き換える（入力中は日本語入力の変換を邪魔しないよう書き換えない） */
function toHalfWidth(
  row: { monthly: string; monthOnly: string },
  key: 'monthly' | 'monthOnly',
): void {
  row[key] = toHalfWidthNumber(row[key])
}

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
  <div class="budgets">
    <KakeiboTabs />

    <div class="head-row">
      <MonthSwitcher />
      <NButton v-if="!editing && !loadError" type="primary" size="large" @click="startEdit">
        <template #icon><AppIcon name="edit" /></template>
        予算を編集
      </NButton>
    </div>

    <NAlert type="info" :show-icon="false" class="help">
      予算は、<strong>毎月同じ金額</strong>が自動で使われます（一度決めれば、月ごとに入れ直す必要はありません）。特定の月だけ変えたいときは、「予算を編集」で<strong>「この月だけ」</strong>に金額を入れます。
    </NAlert>

    <div v-if="loading && !rows.length" class="loading">
      <NSpin size="small" />
      <span>読み込み中…</span>
    </div>
    <NAlert v-else-if="loadError" type="error" role="alert">{{ loadError }}</NAlert>

    <template v-else-if="!editing">
      <template v-if="statuses.length">
        <!-- 予算の合計（ホームの収支と同じ、色の付いた帯） -->
        <section class="hero" aria-labelledby="total-title">
          <header class="hero-head">
            <span class="icon icon-on-dark" aria-hidden="true"><AppIcon name="pie" /></span>
            <h2 id="total-title" class="hero-title">予算の合計</h2>
            <span class="chip-on-dark">{{ formatMonth(filters.month) }}・家族全体</span>
          </header>
          <div class="hero-body">
            <div>
              <div class="label-on-dark">
                {{ total.spent > total.budget ? 'オーバー' : '残り' }}
              </div>
              <div class="hero-number">
                {{ formatYen(Math.abs(total.budget - total.spent)) }}
              </div>
            </div>
            <dl class="hero-stats">
              <div>
                <dt>予算</dt>
                <dd>{{ formatYen(total.budget) }}</dd>
              </div>
              <div>
                <dt>使った金額</dt>
                <dd>{{ formatYen(total.spent) }}</dd>
              </div>
            </dl>
          </div>
          <div class="ratio">
            <div class="ratio-bar" role="img" :aria-label="`予算の${total.rate}%を使いました`">
              <div class="ratio-fill" :style="{ width: `${Math.min(total.rate, 100)}%` }" />
            </div>
            <span class="ratio-text">予算の {{ total.rate }}% を使用</span>
          </div>
        </section>

        <ul class="budget-grid">
          <li v-for="s in statuses" :key="s.category_id" class="budget-card">
            <div class="budget-top">
              <span class="budget-name">{{ s.name }}</span>
              <NTag v-if="s.month_only !== null" size="small" round :bordered="false" type="info"
                >この月だけの金額</NTag
              >
              <span class="budget-rate" :class="`rate-${budgetStatus(s.rate)}`">{{ s.rate }}%</span>
            </div>
            <NProgress
              type="line"
              :percentage="Math.min(s.rate, 100)"
              :status="budgetStatus(s.rate)"
              :show-indicator="false"
              :height="10"
              :border-radius="5"
              :aria-label="`${s.name}の予算の使用率`"
            />
            <div class="budget-bottom">
              <span>{{ formatYen(s.spent) }} / {{ formatYen(s.budget) }}</span>
              <span v-if="s.spent > s.budget" class="rate-error"
                >{{ formatYen(s.spent - s.budget) }} オーバー</span
              >
              <span v-else>残り {{ formatYen(s.budget - s.spent) }}</span>
            </div>
          </li>
        </ul>
      </template>
      <section v-else class="tile">
        <NEmpty description="予算はまだ決めていません。「予算を編集」から決められます。" />
      </section>
    </template>

    <form v-else class="tile" novalidate @submit.prevent="save" @keydown.enter="preventImeEnter">
      <header class="tile-head">
        <span class="icon icon-orange" aria-hidden="true"><AppIcon name="edit" /></span>
        <h2 class="tile-title">予算を編集</h2>
        <span class="chip">{{ formatMonth(filters.month) }}</span>
      </header>
      <p class="sub-text edit-note">
        ふだんは「毎月」の列だけ入れれば十分です。「この月だけ」に入れると、{{
          formatMonth(filters.month)
        }}だけはその金額が「毎月」の金額の代わりに使われます。空にすると、その予算はなくなります。
      </p>

      <div class="edit-list">
        <div class="edit-row edit-head" aria-hidden="true">
          <span>費目</span>
          <span>毎月</span>
          <span>この月だけ</span>
        </div>
        <div v-for="c in rows" :key="c.category_id" class="edit-row">
          <span class="edit-name">{{ c.name }}</span>
          <NInput
            v-model:value="form[c.category_id].monthly"
            size="large"
            class="amount-input"
            :input-props="{ inputmode: 'numeric', 'aria-label': `${c.name}の毎月の予算` }"
            @blur="toHalfWidth(form[c.category_id], 'monthly')"
          >
            <template #suffix>円</template>
          </NInput>
          <NInput
            v-model:value="form[c.category_id].monthOnly"
            size="large"
            class="amount-input"
            :input-props="{ inputmode: 'numeric', 'aria-label': `${c.name}のこの月だけの予算` }"
            @blur="toHalfWidth(form[c.category_id], 'monthOnly')"
          >
            <template #suffix>円</template>
          </NInput>
        </div>
      </div>

      <NAlert v-if="error" type="error" role="alert" class="form-error">{{ error }}</NAlert>
      <div class="form-buttons">
        <NButton size="large" :disabled="sending" @click="editing = false">やめる</NButton>
        <NButton
          type="primary"
          size="large"
          attr-type="submit"
          class="save-button"
          :loading="sending"
          :disabled="sending"
        >
          保存
        </NButton>
      </div>
    </form>
  </div>
</template>

<style scoped>
.budgets {
  font-variant-numeric: tabular-nums; /* 数字の幅をそろえて、桁が縦にそろうようにする */
}

.head-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  margin-bottom: 16px;
}

.help {
  margin-bottom: 16px;
  font-size: 14px;
}

.loading {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 8px;
  padding: 32px;
  color: var(--color-sub);
}

/* ---- カード（ホームと同じ見た目） ---- */
.tile,
.budget-card {
  border: 1px solid #e6eaf0;
  border-radius: 14px;
  background: #fff;
  box-shadow:
    0 1px 2px rgba(16, 24, 40, 0.04),
    0 4px 12px rgba(16, 24, 40, 0.06);
}

.tile {
  padding: 20px;
}

.tile-head,
.hero-head {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-bottom: 14px;
}

.tile-title,
.hero-title {
  margin: 0;
  font-size: 16px;
  font-weight: 700;
}

.chip,
.chip-on-dark {
  margin-left: auto;
  padding: 2px 10px;
  border-radius: 999px;
  font-size: 12px;
  white-space: nowrap;
}

.chip {
  background: #f1f4f8;
  color: var(--color-sub);
}

.icon {
  display: inline-flex;
  flex: none;
  align-items: center;
  justify-content: center;
  width: 34px;
  height: 34px;
  border-radius: 10px;
}

.icon-orange {
  background: #fdf1e5;
  color: #d9822b;
}

/* ---- 予算の合計（色の付いた帯） ---- */
.hero {
  margin-bottom: 16px;
  padding: 20px;
  border-radius: 14px;
  background: linear-gradient(135deg, #2f5d8a 0%, #1f3f63 100%);
  color: #fff;
}

.icon-on-dark,
.chip-on-dark {
  background: rgba(255, 255, 255, 0.16);
  color: #fff;
}

.label-on-dark {
  color: rgba(255, 255, 255, 0.75);
  font-size: 13px;
}

.hero-body {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-end;
  justify-content: space-between;
  gap: 16px;
}

.hero-number {
  font-size: 30px;
  font-weight: 700;
  line-height: 1.2;
}

.hero-stats {
  display: flex;
  gap: 24px;
  margin: 0;
}

.hero-stats dt {
  color: rgba(255, 255, 255, 0.75);
  font-size: 13px;
}

.hero-stats dd {
  margin: 0;
  font-size: 18px;
  font-weight: 700;
}

.ratio {
  display: flex;
  align-items: center;
  gap: 12px;
  margin-top: 16px;
}

.ratio-bar {
  flex: 1;
  height: 8px;
  border-radius: 4px;
  background: rgba(255, 255, 255, 0.2);
  overflow: hidden;
}

.ratio-fill {
  height: 100%;
  border-radius: 4px;
  background: #fff;
}

.ratio-text {
  font-size: 13px;
  white-space: nowrap;
}

/* ---- 費目ごとの予算（PC では2列） ---- */
.budget-grid {
  display: grid;
  gap: 12px;
  margin: 0;
  padding: 0;
  list-style: none;
}

@media (min-width: 768px) {
  .budget-grid {
    grid-template-columns: 1fr 1fr;
  }
}

.budget-card {
  display: flex;
  flex-direction: column;
  gap: 8px;
  padding: 16px 20px;
}

.budget-top {
  display: flex;
  align-items: center;
  gap: 8px;
}

.budget-name {
  font-weight: 700;
}

.budget-rate {
  margin-left: auto;
  font-size: 18px;
  font-weight: 700;
}

.budget-bottom {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  gap: 4px 8px;
  color: var(--color-sub);
  font-size: 13px;
}

.rate-default {
  color: var(--color-primary);
}

.rate-warning {
  color: #d9822b;
}

.rate-error {
  color: var(--color-danger);
  font-weight: 700;
}

/* ---- 編集 ---- */
.edit-note {
  margin: 0 0 16px;
}

.edit-list {
  display: flex;
  flex-direction: column;
  gap: 8px;
}

.edit-row {
  display: grid;
  grid-template-columns: minmax(5em, 1fr) minmax(0, 1.2fr) minmax(0, 1.2fr);
  align-items: center;
  gap: 8px;
}

.edit-head {
  color: var(--color-sub);
  font-size: 13px;
  font-weight: 600;
}

.edit-name {
  overflow: hidden;
  font-size: 14px;
  font-weight: 600;
  text-overflow: ellipsis;
}

.amount-input :deep(input) {
  text-align: right;
}

.form-error {
  margin-top: 12px;
}

.save-button {
  min-width: 120px;
}
</style>
