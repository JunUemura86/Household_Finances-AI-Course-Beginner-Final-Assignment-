<script setup lang="ts">
// SC-08 資産（F-16、F-17、D-4 3-3）：資産の合計と推移（API-18）、月末残高の入力（API-19・API-20）
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { Line } from 'vue-chartjs'
import {
  CategoryScale,
  Chart as ChartJS,
  LinearScale,
  LineElement,
  PointElement,
  Tooltip,
  type ChartOptions,
} from 'chart.js'
import { NAlert, NButton, NInput, NSelect, NSpin, NTable, NTag } from 'naive-ui'
import AppIcon from '@/components/AppIcon.vue'
import MemberSwitch from '@/components/MemberSwitch.vue'
import { filters } from '@/components/useFilters'
import { showToast } from '@/components/useToast'
import { asApiError } from '@/api/client'
import {
  fetchAssets,
  fetchBalances,
  saveBalances,
  type AssetSummary,
  type BalanceRow,
} from '@/api/assets'
import { fetchMembers } from '@/api/settings'
import type { Member } from '@/types/models'
import { addMonths, monthOf, today } from '@/utils/date'
import { formatMonth, formatYen } from '@/utils/format'
import { preventImeEnter } from '@/utils/ime'
import { parseInteger, toHalfWidthNumber } from '@/utils/number'

ChartJS.register(LineElement, PointElement, CategoryScale, LinearScale, Tooltip)

// グラフの色：レポートの「支出」と同じ、検査済みの青
const COLOR_LINE = '#257de0'

// ---- 資産の合計と推移（API-18） ----
const summary = ref<AssetSummary>({ as_of_month: null, total: 0, diff_from_prev: null, trend: [] })
const trend = computed(() => summary.value.trend)
const summaryError = ref('')
// 名義を続けて切り替えたときに、古い返事で上書きしないよう、何回目の読み込みかを覚える
let summaryCount = 0

async function loadSummary(): Promise<void> {
  const count = ++summaryCount
  try {
    const result = await fetchAssets(filters.memberId)
    if (count !== summaryCount) return
    summary.value = result
    summaryError.value = ''
  } catch (e) {
    if (count === summaryCount) summaryError.value = asApiError(e).message
  }
}
watch(() => filters.memberId, loadSummary, { immediate: true })

const chartData = computed(() => ({
  labels: trend.value.map((t) => `${Number(t.month.slice(5))}月`),
  datasets: [
    {
      label: '資産の合計',
      data: trend.value.map((t) => t.total),
      borderColor: COLOR_LINE,
      backgroundColor: COLOR_LINE,
      borderWidth: 2,
      pointRadius: 4,
      pointHoverRadius: 6,
      tension: 0,
    },
  ],
}))

const chartOptions: ChartOptions<'line'> = {
  responsive: true,
  maintainAspectRatio: false,
  interaction: { mode: 'index', intersect: false },
  plugins: {
    tooltip: { callbacks: { label: (ctx) => formatYen(Number(ctx.parsed.y)) } },
  },
  scales: {
    x: { grid: { display: false } },
    y: {
      grid: { color: '#eef1f5' },
      border: { display: false },
      ticks: { callback: (value) => `${Number(value) / 10000}万` },
    },
  },
}

const signed = (n: number) => (n > 0 ? `+${formatYen(n)}` : formatYen(n))

// ---- 月末残高の入力（API-19・API-20：全部の口座をまとめて保存する） ----

const thisMonth = monthOf(today())
// 月末残高は、次の月に入ってから入力するので、最初は先月を選んでおく
const inputMonth = ref(addMonths(thisMonth, -1))
const monthOptions = Array.from({ length: 12 }, (_, i) => addMonths(thisMonth, -i)).map((m) => ({
  label: `${formatMonth(m)}末`,
  value: m,
}))
const rows = ref<BalanceRow[]>([])
const form = reactive<Record<number, string>>({})
const error = ref('')
const loadingForm = ref(true)
// 保存の途中は、ボタンを押せないようにする（二重に保存しないため）
const sending = ref(false)
let formCount = 0

/** 入力欄に、その月の残高を入れる */
function fillForm(list: BalanceRow[]): void {
  rows.value = list
  for (const b of list) form[b.account_id] = b.amount === null ? '' : String(b.amount)
}

async function loadForm(): Promise<void> {
  const count = ++formCount
  loadingForm.value = true
  try {
    const list = await fetchBalances(inputMonth.value)
    if (count !== formCount) return
    fillForm(list)
    error.value = ''
  } catch (e) {
    if (count === formCount) error.value = asApiError(e).message
  } finally {
    if (count === formCount) loadingForm.value = false
  }
}
watch(inputMonth, loadForm, { immediate: true })

// 口座の名義（夫・妻）の表示
const members = ref<Member[]>([])
onMounted(async () => {
  try {
    members.value = await fetchMembers()
  } catch {
    // 読めなくても入力はできる（名義の表示がなくなるだけ）
  }
})
const memberName = (id: number) => members.value.find((m) => m.id === id)?.name ?? ''

/** 欄から離れたときに、全角の数字を半角に書き換える（入力中は日本語入力の変換を邪魔しないよう書き換えない） */
function toHalfWidth(accountId: number): void {
  form[accountId] = toHalfWidthNumber(form[accountId])
}

/** 空なら null、数として読めればその数、読めなければ入力した文字のまま（サーバーに間違いを返してもらう） */
const toAmount = (text: string): number | string | null =>
  parseInteger(text) ?? (text.trim() || null)

async function save(): Promise<void> {
  sending.value = true
  try {
    const list = await saveBalances(
      inputMonth.value,
      rows.value.map((b) => ({ account_id: b.account_id, amount: toAmount(form[b.account_id]) })),
    )
    fillForm(list)
    error.value = ''
    showToast('保存しました')
    void loadSummary() // 合計とグラフも新しくする
  } catch (e) {
    error.value = asApiError(e).message
  } finally {
    sending.value = false
  }
}
</script>

<template>
  <div class="assets">
    <div class="toolbar">
      <MemberSwitch />
    </div>

    <NAlert v-if="summaryError" type="error" role="alert" class="alert">{{ summaryError }}</NAlert>

    <!-- 資産の合計：いちばん大事なので、色の付いた帯にする（ホームと同じ） -->
    <section class="hero" aria-labelledby="total-title">
      <header class="tile-head">
        <span class="icon icon-on-dark" aria-hidden="true"><AppIcon name="bank" /></span>
        <h2 id="total-title" class="tile-title">資産の合計</h2>
        <span v-if="summary.as_of_month" class="chip chip-on-dark"
          >{{ formatMonth(summary.as_of_month) }}末時点</span
        >
      </header>
      <div class="hero-number">{{ formatYen(summary.total) }}</div>
      <div v-if="summary.diff_from_prev !== null" class="hero-diff">
        <NTag
          size="small"
          round
          :bordered="false"
          :type="summary.diff_from_prev < 0 ? 'error' : 'success'"
        >
          {{ summary.diff_from_prev < 0 ? '▼' : '▲' }} {{ signed(summary.diff_from_prev) }}
        </NTag>
        <span class="label-on-dark">先月比</span>
      </div>
      <p v-else-if="!summary.as_of_month" class="label-on-dark empty-note">
        まだ月末残高が入っていません。「月末残高の入力」から入れてください。
      </p>
    </section>

    <div class="asset-grid">
      <!-- 推移のグラフ -->
      <section class="tile" aria-labelledby="trend-title">
        <header class="tile-head">
          <span class="icon icon-blue" aria-hidden="true"><AppIcon name="chart" /></span>
          <h2 id="trend-title" class="tile-title">資産の推移</h2>
        </header>
        <div class="chart">
          <Line
            :data="chartData"
            :options="chartOptions"
            aria-label="資産の合計の推移の折れ線グラフ"
          />
        </div>
        <details class="table-view">
          <summary>表で見る</summary>
          <NTable size="small" class="trend-table">
            <tbody>
              <tr v-for="t in trend" :key="t.month">
                <td>{{ formatMonth(t.month) }}末</td>
                <td>{{ formatYen(t.total) }}</td>
              </tr>
            </tbody>
          </NTable>
        </details>
      </section>

      <!-- 月末残高の入力 -->
      <form
        class="tile"
        aria-labelledby="input-title"
        novalidate
        @submit.prevent="save"
        @keydown.enter="preventImeEnter"
      >
        <header class="tile-head">
          <span class="icon icon-green" aria-hidden="true"><AppIcon name="edit" /></span>
          <h2 id="input-title" class="tile-title">月末残高の入力</h2>
          <NSelect
            v-model:value="inputMonth"
            :options="monthOptions"
            class="month-select"
            aria-label="入力する月"
          />
        </header>
        <p class="sub-text note">
          通帳を見て、月末の残高を入れます。横に先月の残高を出すので、桁の間違いに気づけます。
        </p>

        <div v-if="loadingForm && !rows.length" class="loading">
          <NSpin size="small" />
          <span>読み込み中…</span>
        </div>
        <p v-else-if="!rows.length" class="sub-text">
          口座がまだありません。設定の「口座・カード」で登録してください。
        </p>
        <ul v-else class="balance-list">
          <li v-for="a in rows" :key="a.account_id" class="balance-row">
            <label :for="`balance-${a.account_id}`" class="balance-label">
              <span class="account-name">{{ a.label }}</span>
              <NTag v-if="memberName(a.member_id)" size="small" round :bordered="false">{{
                memberName(a.member_id)
              }}</NTag>
            </label>
            <NInput
              v-model:value="form[a.account_id]"
              size="large"
              class="balance-input"
              :input-props="{ id: `balance-${a.account_id}`, inputmode: 'numeric' }"
              @blur="toHalfWidth(a.account_id)"
            >
              <template #suffix>円</template>
            </NInput>
            <span class="prev">
              先月 {{ a.prev_amount === null ? '未入力' : formatYen(a.prev_amount) }}
            </span>
          </li>
        </ul>

        <NAlert v-if="error" type="error" role="alert" class="form-error">{{ error }}</NAlert>
        <div class="form-buttons">
          <span />
          <NButton
            type="primary"
            size="large"
            attr-type="submit"
            class="save-button"
            :loading="sending"
            :disabled="sending || !rows.length"
          >
            保存
          </NButton>
        </div>
      </form>
    </div>
  </div>
</template>

<style scoped>
.assets {
  font-variant-numeric: tabular-nums; /* 数字の幅をそろえて、桁が縦にそろうようにする */
}

.alert {
  margin-bottom: 16px;
}

/* ---- 並べ方 ---- */
/* スマホ・タブレット：1列 */
.asset-grid {
  display: grid;
  gap: 16px;
}

/* 広い PC：左にグラフ、右に入力 */
@media (min-width: 1024px) {
  .asset-grid {
    grid-template-columns: 1fr 1fr;
    align-items: start;
  }
}

/* ---- カード（ホームと同じ見た目） ---- */
.tile {
  display: flex;
  flex-direction: column;
  min-width: 0;
  padding: 20px;
  border: 1px solid #e6eaf0;
  border-radius: 14px;
  background: #fff;
  box-shadow:
    0 1px 2px rgba(16, 24, 40, 0.04),
    0 4px 12px rgba(16, 24, 40, 0.06);
}

.tile-head {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-bottom: 14px;
}

.tile-title {
  margin: 0;
  font-size: 16px;
  font-weight: 700;
}

.chip {
  margin-left: auto;
  padding: 2px 10px;
  border-radius: 999px;
  font-size: 12px;
  white-space: nowrap;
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

.icon-blue {
  background: var(--color-primary-light);
  color: var(--color-primary);
}

.icon-green {
  background: #e7f5ec;
  color: #1e8e3e;
}

/* ---- 資産の合計（色の付いた帯） ---- */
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

.hero-number {
  font-size: 34px;
  font-weight: 700;
  line-height: 1.2;
}

.hero-diff {
  display: flex;
  align-items: center;
  gap: 8px;
  margin-top: 8px;
}

.empty-note {
  margin: 8px 0 0;
}

/* ---- 推移 ---- */
.chart {
  position: relative;
  height: 260px;
}

.table-view {
  margin-top: 8px;
  font-size: 14px;
}

.table-view summary {
  display: inline-flex;
  align-items: center;
  min-height: 44px;
  color: var(--color-primary);
  font-weight: 600;
  cursor: pointer;
}

.trend-table td:last-child {
  text-align: right;
}

/* ---- 月末残高の入力 ---- */
.month-select {
  width: 150px;
  margin-left: auto;
}

.note {
  margin: 0 0 8px;
}

.loading {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 8px;
  padding: 24px;
  color: var(--color-sub);
}

.balance-list {
  margin: 0;
  padding: 0;
  list-style: none;
}

/* スマホ：口座名を1行目、入力欄と先月を2行目に置く */
.balance-row {
  display: grid;
  grid-template-columns: 1fr auto;
  align-items: center;
  gap: 6px 12px;
  padding: 12px 0;
  border-bottom: 1px solid #eef1f5;
}

.balance-row:last-child {
  border-bottom: none;
}

.balance-label {
  display: flex;
  grid-column: 1 / -1;
  align-items: center;
  gap: 8px;
  min-width: 0;
}

.account-name {
  overflow: hidden;
  font-weight: 600;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.balance-input :deep(input) {
  font-weight: 700;
  text-align: right;
}

.prev {
  color: var(--color-sub);
  font-size: 13px;
  text-align: right;
  white-space: nowrap;
}

.form-error {
  margin-top: 12px;
}

.save-button {
  min-width: 120px;
}
</style>
