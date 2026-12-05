<script setup lang="ts">
// SC-05 レポート（F-10、F-11、F-32、D-4 2-3）：12か月の推移・費目ごとの支出・支出先ランキング
// 月・名義を切り替えるたびに、サーバー（API-07）からまとめて読み込む
import { computed, ref, watch } from 'vue'
import { Bar } from 'vue-chartjs'
import {
  BarElement,
  CategoryScale,
  Chart as ChartJS,
  Legend,
  LinearScale,
  Tooltip,
  type ChartOptions,
} from 'chart.js'
import KakeiboTabs from '@/components/KakeiboTabs.vue'
import MemberSwitch from '@/components/MemberSwitch.vue'
import MonthSwitcher from '@/components/MonthSwitcher.vue'
import { filters } from '@/components/useFilters'
import { asApiError } from '@/api/client'
import { fetchReport, type Report } from '@/api/dashboard'
import { formatMonth, formatYen } from '@/utils/format'

ChartJS.register(BarElement, CategoryScale, LinearScale, Tooltip, Legend)

// グラフの色：色覚の違いがあっても見分けられることを検査済み（dataviz の検査の道具）
const COLOR_INCOME = '#008a17'
const COLOR_EXPENSE = '#257de0'

const report = ref<Report | null>(null)
const loadError = ref('')
// 月・名義を続けて切り替えたときに、古い返事で上書きしないよう、何回目の読み込みかを覚える
let loadCount = 0

async function load(): Promise<void> {
  const count = ++loadCount
  try {
    const result = await fetchReport(filters.month, filters.memberId)
    if (count !== loadCount) return
    report.value = result
    loadError.value = ''
  } catch (e) {
    if (count === loadCount) loadError.value = asApiError(e).message
  }
}
watch(() => [filters.month, filters.memberId], load, { immediate: true })

const trend = computed(() => report.value?.trend ?? [])

const chartData = computed(() => ({
  labels: trend.value.map((t) => `${Number(t.month.slice(5))}月`),
  datasets: [
    {
      label: '収入',
      data: trend.value.map((t) => t.income),
      backgroundColor: COLOR_INCOME,
      borderRadius: 4,
    },
    {
      label: '支出',
      data: trend.value.map((t) => t.expense),
      backgroundColor: COLOR_EXPENSE,
      borderRadius: 4,
    },
  ],
}))

const chartOptions: ChartOptions<'bar'> = {
  responsive: true,
  maintainAspectRatio: false,
  interaction: { mode: 'index', intersect: false },
  plugins: {
    legend: { position: 'top', align: 'start', labels: { boxWidth: 12, boxHeight: 12 } },
    tooltip: {
      callbacks: {
        label: (ctx) => `${ctx.dataset.label}：${formatYen(Number(ctx.parsed.y))}`,
      },
    },
  },
  scales: {
    x: { grid: { display: false } },
    y: {
      beginAtZero: true,
      grid: { color: '#eef1f5' },
      border: { display: false },
      ticks: { callback: (value) => `${Number(value) / 10000}万` },
    },
  },
}

const byCategory = computed(() => report.value?.by_category ?? [])
const categoryTotal = computed(() => byCategory.value.reduce((s, r) => s + r.amount, 0))
const categoryMax = computed(() => Math.max(1, ...byCategory.value.map((r) => r.amount)))

const ranking = computed(() => report.value?.payees ?? [])
</script>

<template>
  <KakeiboTabs />

  <div class="toolbar">
    <MonthSwitcher />
    <MemberSwitch />
  </div>

  <p v-if="loadError" class="field-error" role="alert">{{ loadError }}</p>

  <section class="card section">
    <h2 class="section-title">収支の推移（{{ formatMonth(filters.month) }}までの12か月）</h2>
    <div class="chart">
      <Bar :data="chartData" :options="chartOptions" aria-label="12か月の収入と支出の棒グラフ" />
    </div>
    <details class="table-view">
      <summary>表で見る</summary>
      <table>
        <thead>
          <tr>
            <th>月</th>
            <th>収入</th>
            <th>支出</th>
          </tr>
        </thead>
        <tbody>
          <tr v-for="t in trend" :key="t.month">
            <td>{{ formatMonth(t.month) }}</td>
            <td>{{ formatYen(t.income) }}</td>
            <td>{{ formatYen(t.expense) }}</td>
          </tr>
        </tbody>
      </table>
    </details>
  </section>

  <section class="card section">
    <h2 class="section-title">
      費目ごとの支出 <span class="sub-text">合計 {{ formatYen(categoryTotal) }}</span>
    </h2>
    <ul v-if="byCategory.length" class="category-bars">
      <li v-for="row in byCategory" :key="row.category_id" class="category-row">
        <span class="category-name">{{ row.name }}</span>
        <span class="category-track" aria-hidden="true">
          <span
            class="category-fill"
            :style="{ width: `${(row.amount / categoryMax) * 100}%`, background: COLOR_EXPENSE }"
          />
        </span>
        <span class="category-amount">
          {{ formatYen(row.amount) }}
          <span class="sub-text">{{ Math.round((row.amount / categoryTotal) * 100) }}%</span>
        </span>
      </li>
    </ul>
    <p v-else class="sub-text">この月の支出はありません。</p>
  </section>

  <section class="card section">
    <h2 class="section-title">支出先ランキング</h2>
    <ol v-if="ranking.length" class="ranking">
      <li v-for="(r, index) in ranking" :key="r.payee">
        <span class="rank">{{ index + 1 }}</span>
        <span class="ranking-payee"
          >{{ r.payee }} <span class="sub-text">{{ r.count }}件</span></span
        >
        <span class="ranking-amount">{{ formatYen(r.amount) }}</span>
      </li>
    </ol>
    <p v-else class="sub-text">この月の支出はありません。</p>
  </section>
</template>

<style scoped>
.section {
  margin-bottom: 16px;
}

.section-title {
  margin: 0 0 12px;
  font-size: 16px;
}

.chart {
  position: relative;
  height: 260px;
}

.table-view {
  margin-top: 12px;
  font-size: 14px;
}

.table-view summary {
  min-height: 44px;
  display: flex;
  align-items: center;
  cursor: pointer;
  color: var(--color-primary);
}

.table-view table {
  width: 100%;
  border-collapse: collapse;
}

.table-view th,
.table-view td {
  padding: 4px 8px;
  border-bottom: 1px solid var(--color-border);
  text-align: right;
}

.table-view th:first-child,
.table-view td:first-child {
  text-align: left;
}

.category-bars,
.ranking {
  margin: 0;
  padding: 0;
  list-style: none;
}

.category-row {
  display: grid;
  grid-template-columns: 7em 1fr auto;
  align-items: center;
  gap: 8px;
  min-height: 36px;
}

.category-name {
  font-size: 14px;
}

.category-track {
  height: 12px;
}

.category-fill {
  display: block;
  height: 100%;
  min-width: 2px;
  border-radius: 0 4px 4px 0;
}

.category-amount {
  min-width: 9em;
  text-align: right;
  font-size: 14px;
}

.ranking li {
  display: flex;
  align-items: center;
  gap: 12px;
  min-height: 44px;
  border-bottom: 1px solid var(--color-border);
}

.ranking li:last-child {
  border-bottom: none;
}

.rank {
  width: 24px;
  color: var(--color-sub);
  text-align: center;
}

.ranking-payee {
  flex: 1;
  min-width: 0;
}

.ranking-amount {
  font-weight: 700;
}
</style>
