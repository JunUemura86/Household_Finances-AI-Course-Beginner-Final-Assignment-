<script setup lang="ts">
// SC-01 ホーム（F-30、D-4 3-2・4-6）：今月の収支・資産の合計・予算・近づいている更新日
// 名義を切り替えるたびに、サーバー（API-17）からまとめて読み込む
import { computed, ref, watch } from 'vue'
import MemberSwitch from '@/components/MemberSwitch.vue'
import { filters } from '@/components/useFilters'
import { asApiError } from '@/api/client'
import { fetchDashboard, type Dashboard } from '@/api/dashboard'
import { notifyTypeLabels } from '@/types/codes'
import { monthOf, today } from '@/utils/date'
import { formatDate, formatMonth, formatYen } from '@/utils/format'

const dashboard = ref<Dashboard | null>(null)
const loadError = ref('')
// 名義を続けて切り替えたときに、古い返事で上書きしないよう、何回目の読み込みかを覚える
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
// 予算は家族全体で1つなので、名義を切り替えても変わらない（F-12）
const topBudgets = computed(() =>
  (dashboard.value?.budgets ?? []).map((b) => ({ ...b, name: b.category_name })),
)
const upcoming = computed(() => dashboard.value?.upcoming ?? [])

const signed = (n: number) => (n > 0 ? `+${formatYen(n)}` : formatYen(n))
</script>

<template>
  <div class="toolbar">
    <MemberSwitch />
  </div>

  <p v-if="loadError" class="field-error" role="alert">{{ loadError }}</p>

  <div class="grid">
    <section class="card">
      <h2 class="card-title">
        今月の収支 <span class="sub-text">{{ formatMonth(thisMonth) }}</span>
      </h2>
      <dl class="summary">
        <dt>収入</dt>
        <dd class="income">{{ formatYen(summary.income) }}</dd>
        <dt>支出</dt>
        <dd>{{ formatYen(summary.expense) }}</dd>
        <dt>差額</dt>
        <dd :class="summary.diff < 0 ? 'danger-text' : 'income'">{{ signed(summary.diff) }}</dd>
      </dl>
    </section>

    <section class="card">
      <h2 class="card-title">
        資産の合計
        <span v-if="assets.as_of_month" class="sub-text"
          >{{ formatMonth(assets.as_of_month) }}末時点</span
        >
      </h2>
      <p class="big-number">{{ formatYen(assets.total) }}</p>
      <p v-if="assets.diff_from_prev !== null" class="sub-text">
        先月より
        <span :class="assets.diff_from_prev < 0 ? 'danger-text' : 'income'">{{
          signed(assets.diff_from_prev)
        }}</span>
      </p>
      <p v-else-if="!assets.as_of_month" class="sub-text">まだ月末残高が入っていません。</p>
      <RouterLink to="/assets" class="more-link">資産を見る</RouterLink>
    </section>

    <section class="card">
      <h2 class="card-title">予算 <span class="sub-text">家族全体</span></h2>
      <ul v-if="topBudgets.length" class="budget-list">
        <li v-for="b in topBudgets" :key="b.category_id">
          <div class="budget-row">
            <span>{{ b.name }}</span>
            <span :class="{ 'danger-text': b.rate > 100 }">{{ b.rate }}%</span>
          </div>
          <div
            class="bar"
            role="progressbar"
            :aria-valuenow="b.rate"
            aria-valuemin="0"
            aria-valuemax="100"
            :aria-label="`${b.name}の予算の使用率`"
          >
            <div
              class="bar-fill"
              :class="{ over: b.rate > 100 }"
              :style="{ width: `${Math.min(b.rate, 100)}%` }"
            />
          </div>
        </li>
      </ul>
      <p v-else class="sub-text">予算はまだ決めていません。</p>
      <RouterLink to="/budgets" class="more-link">すべて見る</RouterLink>
    </section>

    <section class="card">
      <h2 class="card-title">近づいている更新日</h2>
      <ul v-if="upcoming.length" class="upcoming-list">
        <li v-for="u in upcoming" :key="`${u.insurance_id}-${u.notify_type}`">
          <RouterLink :to="`/insurances/${u.insurance_id}`" class="upcoming-link">
            <span>
              {{ u.product_name }}
              <span class="sub-text"
                >{{ notifyTypeLabels[u.notify_type] }} {{ formatDate(u.target_date) }}</span
              >
            </span>
            <span class="danger-text">あと{{ u.days_left }}日</span>
          </RouterLink>
        </li>
      </ul>
      <p v-else class="sub-text">30日以内に更新日・満期日を迎える保険はありません。</p>
    </section>
  </div>
</template>

<style scoped>
.grid {
  display: grid;
  gap: 16px;
}

@media (min-width: 768px) {
  .grid {
    grid-template-columns: 1fr 1fr;
  }
}

.card-title {
  margin: 0 0 12px;
  font-size: 16px;
}

.summary {
  display: grid;
  grid-template-columns: auto 1fr;
  gap: 4px 16px;
  margin: 0;
}

.summary dt {
  color: var(--color-sub);
}

.summary dd {
  margin: 0;
  text-align: right;
  font-size: 18px;
  font-weight: 700;
}

.big-number {
  margin: 0;
  font-size: 26px;
  font-weight: 700;
}

.more-link {
  display: inline-flex;
  align-items: center;
  min-height: 44px;
}

.budget-list,
.upcoming-list {
  margin: 0;
  padding: 0;
  list-style: none;
}

.budget-list li {
  margin-bottom: 12px;
}

.budget-row {
  display: flex;
  justify-content: space-between;
}

.bar {
  height: 8px;
  border-radius: 4px;
  background: var(--color-bg);
  overflow: hidden;
}

.bar-fill {
  height: 100%;
  border-radius: 4px;
  background: var(--color-primary);
}

.bar-fill.over {
  background: var(--color-danger);
}

.upcoming-link {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  min-height: 48px;
  color: var(--color-text);
  text-decoration: none;
}
</style>
