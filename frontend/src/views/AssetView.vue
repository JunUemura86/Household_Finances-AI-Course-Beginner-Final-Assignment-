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
import MemberSwitch from '@/components/MemberSwitch.vue'
import { filters } from '@/components/useFilters'
import { showToast } from '@/components/useToast'
import { vHalfWidthNumber } from '@/components/halfWidthNumber'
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
import { parseInteger } from '@/utils/number'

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
const monthOptions = Array.from({ length: 12 }, (_, i) => addMonths(thisMonth, -i))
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
  <div class="toolbar">
    <MemberSwitch />
  </div>

  <section class="card section">
    <h2 class="section-title">
      資産の合計
      <span v-if="summary.as_of_month" class="sub-text"
        >{{ formatMonth(summary.as_of_month) }}末時点</span
      >
    </h2>
    <p v-if="summaryError" class="field-error" role="alert">{{ summaryError }}</p>
    <p v-else-if="!summary.as_of_month" class="sub-text">
      まだ月末残高が入っていません。下の「月末残高の入力」から入れてください。
    </p>
    <p class="big-number">{{ formatYen(summary.total) }}</p>
    <p v-if="summary.diff_from_prev !== null" class="sub-text">
      先月より
      <span :class="summary.diff_from_prev < 0 ? 'danger-text' : 'income'">{{
        signed(summary.diff_from_prev)
      }}</span>
    </p>
    <div class="chart">
      <Line :data="chartData" :options="chartOptions" aria-label="資産の合計の推移の折れ線グラフ" />
    </div>
    <details class="table-view">
      <summary>表で見る</summary>
      <table>
        <tbody>
          <tr v-for="t in trend" :key="t.month">
            <td>{{ formatMonth(t.month) }}末</td>
            <td>{{ formatYen(t.total) }}</td>
          </tr>
        </tbody>
      </table>
    </details>
  </section>

  <form class="card section" novalidate @submit.prevent="save" @keydown.enter="preventImeEnter">
    <div class="input-header">
      <h2 class="section-title">月末残高の入力</h2>
      <select v-model="inputMonth" aria-label="入力する月">
        <option v-for="m in monthOptions" :key="m" :value="m">{{ formatMonth(m) }}末</option>
      </select>
    </div>
    <p class="sub-text">
      通帳を見て、月末の残高を入れます。横に先月の残高を出すので、桁の間違いに気づけます。
    </p>

    <p v-if="loadingForm && !rows.length" class="sub-text">読み込み中…</p>
    <p v-else-if="!rows.length" class="sub-text">
      口座がまだありません。設定の「口座・カード」で登録してください。
    </p>
    <div v-for="a in rows" :key="a.account_id" class="balance-row">
      <label :for="`balance-${a.account_id}`" class="balance-label">
        {{ a.label }}
        <span class="sub-text">（{{ memberName(a.member_id) }}）</span>
      </label>
      <div class="balance-input">
        <input
          :id="`balance-${a.account_id}`"
          v-model="form[a.account_id]"
          v-half-width-number
          type="text"
          inputmode="numeric"
        />
        <span>円</span>
      </div>
      <span class="sub-text prev">
        先月 {{ a.prev_amount === null ? '未入力' : formatYen(a.prev_amount) }}
      </span>
    </div>

    <p v-if="error" class="field-error" role="alert">{{ error }}</p>
    <div class="form-buttons">
      <span />
      <button type="submit" class="primary" :disabled="sending || !rows.length">保存</button>
    </div>
  </form>
</template>

<style scoped>
.section {
  margin-bottom: 16px;
}

.section-title {
  margin: 0 0 8px;
  font-size: 16px;
}

.big-number {
  margin: 0;
  font-size: 26px;
  font-weight: 700;
}

.chart {
  position: relative;
  height: 240px;
  margin-top: 12px;
}

.table-view {
  margin-top: 12px;
  font-size: 14px;
}

.table-view summary {
  display: flex;
  align-items: center;
  min-height: 44px;
  color: var(--color-primary);
  cursor: pointer;
}

.table-view td {
  padding: 4px 16px 4px 0;
}

.input-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
}

.balance-row {
  display: grid;
  grid-template-columns: 1fr;
  gap: 4px;
  padding: 12px 0;
  border-bottom: 1px solid var(--color-border);
}

.balance-input {
  display: flex;
  align-items: center;
  gap: 8px;
}

.balance-input input {
  flex: 1;
  min-width: 0;
  text-align: right;
}

@media (min-width: 768px) {
  .balance-row {
    grid-template-columns: 1fr 200px 160px;
    align-items: center;
  }

  .prev {
    text-align: right;
  }
}
</style>
