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
import { NAlert, NEmpty, NTable } from 'naive-ui'
import AppIcon from '@/components/AppIcon.vue'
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
const rankingMax = computed(() => Math.max(1, ...ranking.value.map((r) => r.amount)))

const percent = (amount: number) =>
  categoryTotal.value > 0 ? Math.round((amount / categoryTotal.value) * 100) : 0
</script>

<template>
  <div class="report">
    <KakeiboTabs />

    <div class="toolbar">
      <MonthSwitcher />
      <MemberSwitch />
    </div>

    <NAlert v-if="loadError" type="error" role="alert" class="alert">{{ loadError }}</NAlert>

    <div class="report-grid">
      <!-- 収支の推移 -->
      <section class="tile trend" aria-labelledby="trend-title">
        <header class="tile-head">
          <span class="icon icon-blue" aria-hidden="true"><AppIcon name="chart" /></span>
          <h2 id="trend-title" class="tile-title">収支の推移</h2>
          <span class="chip">{{ formatMonth(filters.month) }}までの12か月</span>
        </header>
        <div class="chart">
          <Bar
            :data="chartData"
            :options="chartOptions"
            aria-label="12か月の収入と支出の棒グラフ"
          />
        </div>
        <details class="table-view">
          <summary>表で見る</summary>
          <NTable size="small" :single-line="false" class="trend-table">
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
          </NTable>
        </details>
      </section>

      <!-- 費目ごとの支出 -->
      <section class="tile" aria-labelledby="category-title">
        <header class="tile-head">
          <span class="icon icon-orange" aria-hidden="true"><AppIcon name="pie" /></span>
          <h2 id="category-title" class="tile-title">費目ごとの支出</h2>
          <span class="chip">合計 {{ formatYen(categoryTotal) }}</span>
        </header>
        <ul v-if="byCategory.length" class="category-bars">
          <li v-for="row in byCategory" :key="row.category_id" class="category-row">
            <div class="row-head">
              <span class="category-name">{{ row.name }}</span>
              <span class="category-amount">{{ formatYen(row.amount) }}</span>
              <span class="category-percent">{{ percent(row.amount) }}%</span>
            </div>
            <span class="track" aria-hidden="true">
              <span
                class="fill"
                :style="{
                  width: `${(row.amount / categoryMax) * 100}%`,
                  background: COLOR_EXPENSE,
                }"
              />
            </span>
          </li>
        </ul>
        <NEmpty v-else size="small" description="この月の支出はありません。" class="empty" />
      </section>

      <!-- 支出先ランキング -->
      <section class="tile" aria-labelledby="ranking-title">
        <header class="tile-head">
          <span class="icon icon-gold" aria-hidden="true"><AppIcon name="trophy" /></span>
          <h2 id="ranking-title" class="tile-title">支出先ランキング</h2>
        </header>
        <ol v-if="ranking.length" class="ranking">
          <li v-for="(r, index) in ranking" :key="r.payee" class="ranking-row">
            <span class="rank" :class="index < 3 ? `rank-${index + 1}` : ''">{{ index + 1 }}</span>
            <div class="ranking-main">
              <div class="row-head">
                <span class="ranking-payee">{{ r.payee }}</span>
                <span class="ranking-count">{{ r.count }}件</span>
                <span class="ranking-amount">{{ formatYen(r.amount) }}</span>
              </div>
              <span class="track thin" aria-hidden="true">
                <span
                  class="fill rank-fill"
                  :style="{ width: `${(r.amount / rankingMax) * 100}%` }"
                />
              </span>
            </div>
          </li>
        </ol>
        <NEmpty v-else size="small" description="この月の支出はありません。" class="empty" />
      </section>
    </div>
  </div>
</template>

<style scoped>
.report {
  font-variant-numeric: tabular-nums; /* 数字の幅をそろえて、桁が縦にそろうようにする */
}

.alert {
  margin-bottom: 16px;
}

/* ---- 並べ方 ---- */
/* スマホ・タブレット：1列 */
.report-grid {
  display: grid;
  gap: 16px;
}

/* 広い PC：上にグラフを横いっぱい、下に費目とランキングを2つ並べる */
@media (min-width: 1024px) {
  .report-grid {
    grid-template-columns: 1fr 1fr;
  }

  .trend {
    grid-column: 1 / -1;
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
  background: #f1f4f8;
  color: var(--color-sub);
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

.icon-orange {
  background: #fdf1e5;
  color: #d9822b;
}

.icon-gold {
  background: #fdf6e0;
  color: #b7870f;
}

.empty {
  padding: 12px 0;
}

/* ---- 収支の推移 ---- */
.chart {
  position: relative;
  height: 280px;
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

.trend-table th,
.trend-table td {
  text-align: right;
}

.trend-table th:first-child,
.trend-table td:first-child {
  text-align: left;
}

/* ---- 横棒（費目・ランキング共通） ---- */
.category-bars,
.ranking {
  display: flex;
  flex-direction: column;
  gap: 12px;
  margin: 0;
  padding: 0;
  list-style: none;
}

.row-head {
  display: flex;
  align-items: baseline;
  gap: 8px;
  margin-bottom: 4px;
}

.track {
  display: block;
  height: 10px;
  border-radius: 5px;
  background: #f1f4f8;
  overflow: hidden;
}

.track.thin {
  height: 6px;
}

.fill {
  display: block;
  height: 100%;
  min-width: 4px;
  border-radius: 5px;
}

/* ---- 費目ごとの支出 ---- */
.category-name {
  flex: 1;
  min-width: 0;
  font-size: 14px;
  font-weight: 600;
}

.category-amount {
  font-weight: 700;
}

.category-percent {
  min-width: 3em;
  color: var(--color-sub);
  font-size: 13px;
  text-align: right;
}

/* ---- 支出先ランキング ---- */
.ranking-row {
  display: flex;
  align-items: center;
  gap: 12px;
}

.rank {
  display: inline-flex;
  flex: none;
  align-items: center;
  justify-content: center;
  width: 28px;
  height: 28px;
  border-radius: 50%;
  background: #f1f4f8;
  color: var(--color-sub);
  font-size: 13px;
  font-weight: 700;
}

/* 1〜3位は、金・銀・銅の色の丸にする */
.rank-1 {
  background: #f5c542;
  color: #5c4300;
}

.rank-2 {
  background: #cfd6de;
  color: #37414d;
}

.rank-3 {
  background: #e0a27a;
  color: #5a2e10;
}

.ranking-main {
  flex: 1;
  min-width: 0;
}

.ranking-payee {
  flex: 1;
  min-width: 0;
  overflow: hidden;
  font-size: 14px;
  font-weight: 600;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.ranking-count {
  color: var(--color-sub);
  font-size: 13px;
}

.ranking-amount {
  font-weight: 700;
}

.rank-fill {
  background: #9db7d3;
}
</style>
