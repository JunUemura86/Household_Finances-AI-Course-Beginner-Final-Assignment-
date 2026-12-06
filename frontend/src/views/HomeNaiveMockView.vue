<script setup lang="ts">
// 【モック・Issue #37】Naive UI 版のホーム（SC-01）。今のホームと見比べるためだけの画面
// データの読み込みは HomeView.vue と同じ。見た目だけ変えている
// PC では4つの情報がスクロールせずに見えるよう、上の段に「収支・資産」、下の段に「予算・更新日」を置く
import { computed, ref, watch } from 'vue'
import {
  NAlert,
  NConfigProvider,
  NEmpty,
  NProgress,
  NTag,
  dateJaJP,
  jaJP,
  type GlobalThemeOverrides,
} from 'naive-ui'
import MemberSwitch from '@/components/MemberSwitch.vue'
import { filters } from '@/components/useFilters'
import { asApiError } from '@/api/client'
import { fetchDashboard, type Dashboard } from '@/api/dashboard'
import { notifyTypeLabels } from '@/types/codes'
import { monthOf, today } from '@/utils/date'
import { formatMonth, formatYen } from '@/utils/format'

// 今の base.css の色をそのまま Naive UI に引き継ぐ
const themeOverrides: GlobalThemeOverrides = {
  common: {
    primaryColor: '#2f5d8a',
    primaryColorHover: '#244a6e',
    primaryColorPressed: '#244a6e',
    successColor: '#1e8e3e',
    warningColor: '#d9822b',
    errorColor: '#c62828',
    borderRadius: '8px',
    fontFamily:
      "-apple-system, BlinkMacSystemFont, 'Hiragino Sans', 'Hiragino Kaku Gothic ProN', 'Noto Sans JP', 'Yu Gothic UI', sans-serif",
    fontSize: '15px',
  },
}

const dashboard = ref<Dashboard | null>(null)
const loadError = ref('')
let loadCount = 0

async function load(): Promise<void> {
  const count = ++loadCount
  try {
    const result = await fetchDashboard(filters.memberId)
    if (count !== loadCount) return
    dashboard.value = result
    loadError.value = ''
  } catch (e) {
    if (count === loadCount) loadError.value = asApiError(e).message
  }
}
watch(() => filters.memberId, load, { immediate: true })

const thisMonth = computed(() => dashboard.value?.month ?? monthOf(today()))
const summary = computed(() => dashboard.value?.summary ?? { income: 0, expense: 0, diff: 0 })
const assets = computed(
  () => dashboard.value?.assets ?? { as_of_month: null, total: 0, diff_from_prev: null },
)
const topBudgets = computed(() => dashboard.value?.budgets ?? [])
const upcoming = computed(() => dashboard.value?.upcoming ?? [])

// 収入のうち、どれだけ使ったか（収支の横棒）
const spentRate = computed(() => {
  const { income, expense } = summary.value
  if (income <= 0) return expense > 0 ? 100 : 0
  return Math.round((expense / income) * 100)
})

const signed = (n: number) => (n > 0 ? `+${formatYen(n)}` : formatYen(n))

// 予算の使った割合で色を変える：80% までは青、100% までは黄色、超えたら赤
const budgetStatus = (rate: number) =>
  rate > 100 ? 'error' : rate > 80 ? 'warning' : ('default' as const)

// "2026-12-24" → { month: '12月', day: '24' }（カレンダーのような表示）
const calendarOf = (date: string) => {
  const [, m, d] = date.split('-')
  return { month: `${Number(m)}月`, day: String(Number(d)) }
}
</script>

<template>
  <NConfigProvider :theme-overrides="themeOverrides" :locale="jaJP" :date-locale="dateJaJP">
    <div class="home">
      <div class="toolbar">
        <MemberSwitch />
      </div>

      <NAlert v-if="loadError" type="error" class="alert">{{ loadError }}</NAlert>

      <div class="dashboard">
        <!-- 今月の収支：いちばん大事なので、色の付いた帯にする -->
        <section class="tile hero" aria-labelledby="summary-title">
          <header class="tile-head">
            <span class="icon icon-on-dark" aria-hidden="true">
              <svg viewBox="0 0 24 24">
                <rect x="3" y="6" width="18" height="13" rx="2" />
                <path d="M3 10h18M16 14.5h2" />
              </svg>
            </span>
            <h2 id="summary-title" class="tile-title">今月の収支</h2>
            <span class="chip chip-on-dark">{{ formatMonth(thisMonth) }}</span>
          </header>
          <div class="hero-body">
            <div class="hero-main">
              <div class="label-on-dark">差額</div>
              <div class="hero-number">{{ signed(summary.diff) }}</div>
            </div>
            <dl class="hero-stats">
              <div>
                <dt>収入</dt>
                <dd>{{ formatYen(summary.income) }}</dd>
              </div>
              <div>
                <dt>支出</dt>
                <dd>{{ formatYen(summary.expense) }}</dd>
              </div>
            </dl>
          </div>
          <div class="ratio">
            <div class="ratio-bar" role="img" :aria-label="`収入の${spentRate}%を使いました`">
              <div class="ratio-fill" :style="{ width: `${Math.min(spentRate, 100)}%` }" />
            </div>
            <span class="ratio-text">収入の {{ spentRate }}% を使用</span>
          </div>
        </section>

        <!-- 資産の合計 -->
        <section class="tile" aria-labelledby="asset-title">
          <header class="tile-head">
            <span class="icon icon-green" aria-hidden="true">
              <svg viewBox="0 0 24 24">
                <path d="M3 10l9-6 9 6M5 10v8M9.5 10v8M14.5 10v8M19 10v8M3 20h18" />
              </svg>
            </span>
            <h2 id="asset-title" class="tile-title">資産の合計</h2>
            <span v-if="assets.as_of_month" class="chip"
              >{{ formatMonth(assets.as_of_month) }}末</span
            >
          </header>
          <div class="asset-number">{{ formatYen(assets.total) }}</div>
          <div v-if="assets.diff_from_prev !== null" class="asset-diff">
            <NTag
              size="small"
              round
              :bordered="false"
              :type="assets.diff_from_prev < 0 ? 'error' : 'success'"
            >
              {{ assets.diff_from_prev < 0 ? '▼' : '▲' }} {{ signed(assets.diff_from_prev) }}
            </NTag>
            <span class="muted">先月比</span>
          </div>
          <p v-else-if="!assets.as_of_month" class="muted">まだ月末残高が入っていません。</p>
          <RouterLink to="/assets" class="tile-link"
            >資産を見る <span aria-hidden="true">›</span></RouterLink
          >
        </section>

        <!-- 予算 -->
        <section class="tile" aria-labelledby="budget-title">
          <header class="tile-head">
            <span class="icon icon-orange" aria-hidden="true">
              <svg viewBox="0 0 24 24">
                <path d="M12 3a9 9 0 1 0 9 9h-9z" />
                <path d="M15 3.5A9 9 0 0 1 20.5 9H15z" />
              </svg>
            </span>
            <h2 id="budget-title" class="tile-title">予算</h2>
            <span class="chip">家族全体・使った割合の高い順</span>
          </header>
          <ul v-if="topBudgets.length" class="budget-list">
            <li v-for="b in topBudgets" :key="b.category_id">
              <div class="budget-row">
                <span class="budget-name">{{ b.category_name }}</span>
                <span class="budget-rate" :class="`rate-${budgetStatus(b.rate)}`"
                  >{{ b.rate }}%</span
                >
              </div>
              <NProgress
                type="line"
                :percentage="Math.min(b.rate, 100)"
                :status="budgetStatus(b.rate)"
                :show-indicator="false"
                :height="10"
                :border-radius="5"
                :aria-label="`${b.category_name}の予算の使用率`"
              />
              <div class="budget-sub">
                <span>{{ formatYen(b.spent) }} / {{ formatYen(b.budget) }}</span>
                <span v-if="b.budget - b.spent >= 0">残り {{ formatYen(b.budget - b.spent) }}</span>
                <span v-else class="rate-error">{{ formatYen(b.spent - b.budget) }} オーバー</span>
              </div>
            </li>
          </ul>
          <NEmpty v-else size="small" description="予算はまだ決めていません。" class="empty" />
          <RouterLink to="/budgets" class="tile-link"
            >すべての予算 <span aria-hidden="true">›</span></RouterLink
          >
        </section>

        <!-- 近づいている更新日 -->
        <section class="tile" aria-labelledby="upcoming-title">
          <header class="tile-head">
            <span class="icon icon-red" aria-hidden="true">
              <svg viewBox="0 0 24 24">
                <rect x="3" y="5" width="18" height="16" rx="2" />
                <path d="M3 10h18M8 3v4M16 3v4" />
              </svg>
            </span>
            <h2 id="upcoming-title" class="tile-title">近づいている更新日</h2>
            <span class="chip">30日以内</span>
          </header>
          <ul v-if="upcoming.length" class="upcoming-list">
            <li v-for="u in upcoming" :key="`${u.insurance_id}-${u.notify_type}`">
              <RouterLink :to="`/insurances/${u.insurance_id}`" class="upcoming-link">
                <span class="calendar" aria-hidden="true">
                  <span class="calendar-month">{{ calendarOf(u.target_date).month }}</span>
                  <span class="calendar-day">{{ calendarOf(u.target_date).day }}</span>
                </span>
                <span class="upcoming-text">
                  <span class="upcoming-name">{{ u.product_name }}</span>
                  <span class="muted">{{ notifyTypeLabels[u.notify_type] }}</span>
                </span>
                <NTag
                  :type="u.days_left <= 7 ? 'error' : 'warning'"
                  round
                  size="small"
                  :bordered="false"
                  >あと{{ u.days_left }}日</NTag
                >
              </RouterLink>
            </li>
          </ul>
          <NEmpty
            v-else
            size="small"
            description="30日以内に更新日・満期日を迎える保険はありません。"
            class="empty"
          />
          <RouterLink to="/insurances" class="tile-link"
            >保険を見る <span aria-hidden="true">›</span></RouterLink
          >
        </section>
      </div>
    </div>
  </NConfigProvider>
</template>

<style scoped>
.home {
  font-variant-numeric: tabular-nums; /* 数字の幅をそろえて、桁が縦にそろうようにする */
}

.alert {
  margin-bottom: 16px;
}

/* ---- 並べ方 ---- */
/* スマホ：1列 */
.dashboard {
  display: grid;
  gap: 16px;
}

/* タブレット・PC：2列×2段 */
@media (min-width: 768px) {
  .dashboard {
    grid-template-columns: 1fr 1fr;
  }
}

/* 広い PC：上の段は収支を広めに（3:2）、下の段は半分ずつ。スクロールせずに4つとも見える */
@media (min-width: 1200px) {
  .dashboard {
    grid-template-columns: repeat(5, 1fr);
  }

  .dashboard > .tile:nth-child(1) {
    grid-column: span 3;
  }

  .dashboard > .tile:nth-child(2) {
    grid-column: span 2;
  }

  .dashboard > .tile:nth-child(3) {
    grid-column: 1 / span 3;
  }

  .dashboard > .tile:nth-child(4) {
    grid-column: span 2;
  }
}

/* ---- カード ---- */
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
  font-size: 15px;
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

.icon svg {
  width: 20px;
  height: 20px;
  fill: none;
  stroke: currentColor;
  stroke-width: 1.8;
  stroke-linecap: round;
  stroke-linejoin: round;
}

.icon-green {
  background: #e7f5ec;
  color: #1e8e3e;
}

.icon-orange {
  background: #fdf1e5;
  color: #d9822b;
}

.icon-red {
  background: #fdecec;
  color: #c62828;
}

.muted {
  color: var(--color-sub);
  font-size: 13px;
}

.tile-link {
  align-self: flex-start;
  display: inline-flex;
  align-items: center;
  gap: 4px;
  min-height: 44px;
  margin-top: auto;
  font-size: 14px;
  font-weight: 600;
  text-decoration: none;
}

.tile-link:hover {
  text-decoration: underline;
}

.empty {
  padding: 12px 0;
}

/* ---- 今月の収支（色の付いた帯） ---- */
.hero {
  border: none;
  background: linear-gradient(135deg, #2f5d8a 0%, #1f3f63 100%);
  color: #fff;
}

.icon-on-dark {
  background: rgba(255, 255, 255, 0.16);
  color: #fff;
}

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
  font-size: 34px;
  font-weight: 700;
  line-height: 1.2;
  letter-spacing: 0.01em;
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
  margin-top: 18px;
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
  color: rgba(255, 255, 255, 0.85);
  font-size: 12px;
  white-space: nowrap;
}

/* ---- 資産の合計 ---- */
.asset-number {
  font-size: 30px;
  font-weight: 700;
  line-height: 1.2;
}

.asset-diff {
  display: flex;
  align-items: center;
  gap: 8px;
  margin-top: 8px;
}

/* ---- 予算 ---- */
.budget-list,
.upcoming-list {
  margin: 0;
  padding: 0;
  list-style: none;
}

.budget-list li + li {
  margin-top: 14px;
}

.budget-row {
  display: flex;
  justify-content: space-between;
  margin-bottom: 6px;
}

.budget-name {
  font-weight: 600;
}

.budget-rate {
  font-weight: 700;
}

.rate-default {
  color: var(--color-primary);
}

.rate-warning {
  color: #d9822b;
}

.rate-error {
  color: var(--color-danger);
}

.budget-sub {
  display: flex;
  justify-content: space-between;
  margin-top: 4px;
  color: var(--color-sub);
  font-size: 12px;
}

/* ---- 近づいている更新日 ---- */
.upcoming-list {
  max-height: 220px; /* 多いときはカードの中だけスクロールして、画面全体は伸ばさない */
  overflow-y: auto;
}

.upcoming-list li + li {
  border-top: 1px solid #eef1f5;
}

.upcoming-link {
  display: flex;
  align-items: center;
  gap: 12px;
  min-height: 56px;
  padding: 6px 4px;
  border-radius: 8px;
  color: var(--color-text);
  text-decoration: none;
}

.upcoming-link:hover {
  background: #f6f8fb;
}

.calendar {
  display: flex;
  flex: none;
  flex-direction: column;
  align-items: center;
  width: 44px;
  overflow: hidden;
  border: 1px solid #e6eaf0;
  border-radius: 8px;
  background: #fff;
  line-height: 1.2;
}

.calendar-month {
  width: 100%;
  padding: 1px 0;
  background: #c62828;
  color: #fff;
  font-size: 11px;
  text-align: center;
}

.calendar-day {
  padding: 2px 0;
  font-size: 17px;
  font-weight: 700;
}

.upcoming-text {
  display: flex;
  flex: 1;
  flex-direction: column;
  min-width: 0;
}

.upcoming-name {
  overflow: hidden;
  font-weight: 600;
  text-overflow: ellipsis;
  white-space: nowrap;
}
</style>
