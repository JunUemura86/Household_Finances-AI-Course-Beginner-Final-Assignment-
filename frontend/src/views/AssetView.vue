<script setup lang="ts">
// SC-08 資産（F-16、F-17）：資産の合計と推移、月末残高の入力
import { computed, reactive, ref, watch } from 'vue'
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
import { mockDb } from '@/mock/data'
import { activeAccounts, assetSummaryOf, assetTrendOf, balanceOf, memberName } from '@/mock/api'
import { addMonths, monthOf, today } from '@/utils/date'
import { formatMonth, formatYen } from '@/utils/format'
import { preventImeEnter } from '@/utils/ime'
import { parseInteger, toHalfWidthNumber } from '@/utils/number'

ChartJS.register(LineElement, PointElement, CategoryScale, LinearScale, Tooltip)

// グラフの色：レポートの「支出」と同じ、検査済みの青
const COLOR_LINE = '#257de0'

const summary = computed(() => assetSummaryOf(filters.memberId))
const trend = computed(() => assetTrendOf(filters.memberId))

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
const form = reactive<Record<number, string>>({})
const error = ref('')

function loadForm(): void {
  for (const a of activeAccounts()) {
    const value = balanceOf(a.id, inputMonth.value)
    form[a.id] = value === null ? '' : String(value)
  }
  error.value = ''
}
watch(inputMonth, loadForm, { immediate: true })

function save(): void {
  for (const a of activeAccounts()) {
    const text = form[a.id]
    if (toHalfWidthNumber(text) !== '' && (parseInteger(text) ?? -1) < 0) {
      error.value = `「${a.bank_name} ${a.label}」の残高は数字で入力してください`
      return
    }
  }
  for (const a of activeAccounts()) {
    const index = mockDb.balances.findIndex(
      (b) => b.account_id === a.id && b.balance_month === inputMonth.value,
    )
    const value = parseInteger(form[a.id])
    if (value === null) {
      if (index >= 0) mockDb.balances.splice(index, 1)
    } else if (index >= 0) {
      mockDb.balances[index].amount = value
    } else {
      mockDb.balances.push({ account_id: a.id, balance_month: inputMonth.value, amount: value })
    }
  }
  showToast('保存しました')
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
    <p class="big-number">{{ formatYen(summary.total) }}</p>
    <p class="sub-text">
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

    <div v-for="a in activeAccounts()" :key="a.id" class="balance-row">
      <label :for="`balance-${a.id}`" class="balance-label">
        {{ a.bank_name }} {{ a.label }}
        <span class="sub-text">（{{ memberName(a.member_id) }}）</span>
      </label>
      <div class="balance-input">
        <input
          :id="`balance-${a.id}`"
          v-model="form[a.id]"
          v-half-width-number
          type="text"
          inputmode="numeric"
        />
        <span>円</span>
      </div>
      <span class="sub-text prev">
        先月
        {{
          balanceOf(a.id, addMonths(inputMonth, -1)) === null
            ? '未入力'
            : formatYen(balanceOf(a.id, addMonths(inputMonth, -1)) as number)
        }}
      </span>
    </div>

    <p v-if="error" class="field-error">{{ error }}</p>
    <div class="form-buttons">
      <span />
      <button type="submit" class="primary">保存</button>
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
