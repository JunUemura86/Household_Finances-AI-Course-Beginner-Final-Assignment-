<script setup lang="ts">
// SC-11 ローン一覧（F-28、D-4 3-8）
// 残高・進み具合・完済予定・残高の合計は、サーバー（API-51）が計算した値を出す
import { computed, onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { NAlert, NButton, NEmpty, NProgress, NSpin, NTag } from 'naive-ui'
import AppIcon from '@/components/AppIcon.vue'
import HelpButton from '@/components/HelpButton.vue'
import { asApiError } from '@/api/client'
import { fetchLoans, type LoanListItem } from '@/api/loans'
import { formatYen } from '@/utils/format'

const router = useRouter()

const loans = ref<LoanListItem[]>([])
// 残高の合計は、返済中のローンの残高を足したもの（F-28）
const total = ref(0)
const loading = ref(true)
const loadError = ref('')

onMounted(async () => {
  try {
    const result = await fetchLoans()
    loans.value = result.loans
    total.value = result.total_balance
  } catch (e) {
    loadError.value = asApiError(e).message
  } finally {
    loading.value = false
  }
})

const monthText = (month: string | null) =>
  month ? `${month.slice(0, 4)}/${month.slice(5, 7)}` : '－'

// 帯の右上に出す、返済中のローンの数
const activeCount = computed(() => loans.value.filter((l) => l.is_active).length)
</script>

<template>
  <div class="loans">
    <!-- 上の段：繰上返済の試算 -->
    <div class="head-row">
      <span class="sim-note"
        >繰上返済<HelpButton term="prepayment" />をしたら利息がいくら減るかを比べられます</span
      >
      <RouterLink v-slot="{ navigate }" to="/loans/simulation" custom>
        <NButton secondary size="large" @click="navigate">
          <template #icon><AppIcon name="chart" /></template>
          繰上返済の試算
        </NButton>
      </RouterLink>
    </div>

    <!-- 残高の合計（いちばん大事な数字なので、色の付いた帯にする） -->
    <section class="hero" aria-labelledby="total-title">
      <header class="tile-head">
        <span class="icon icon-on-dark" aria-hidden="true"><AppIcon name="house" /></span>
        <h2 id="total-title" class="tile-title">残高の合計</h2>
        <span class="chip chip-on-dark">返済中 {{ activeCount }}件</span>
      </header>
      <div class="hero-number">{{ formatYen(total) }}</div>
    </section>

    <div v-if="loading" class="loading">
      <NSpin size="small" />
      <span>読み込み中…</span>
    </div>
    <NAlert v-else-if="loadError" type="error" role="alert">{{ loadError }}</NAlert>
    <ul v-else-if="loans.length" class="loan-grid">
      <li v-for="loan in loans" :key="loan.id">
        <button
          type="button"
          class="loan-card"
          :class="{ ended: !loan.is_active }"
          @click="router.push(`/loans/${loan.id}`)"
        >
          <span class="loan-top">
            <span class="kind-box" aria-hidden="true"><AppIcon name="house" /></span>
            <span class="loan-name">{{ loan.label }}</span>
            <NTag v-if="!loan.is_active" size="small" round :bordered="false">完済</NTag>
            <AppIcon name="chevronRight" :size="18" class="chevron" />
          </span>
          <span class="balance-label">残高</span>
          <span class="balance">{{ formatYen(loan.balance) }}</span>
          <NProgress
            type="line"
            status="success"
            :percentage="loan.progress_rate"
            :show-indicator="false"
            :height="10"
            :border-radius="5"
            :aria-label="`${loan.label}の返済の進み具合`"
          />
          <span class="loan-bottom">
            <span
              ><strong>{{ loan.progress_rate }}%</strong> 返済済み</span
            >
            <span>完済予定 {{ monthText(loan.payoff_month) }}</span>
          </span>
        </button>
      </li>
    </ul>
    <section v-else class="tile">
      <NEmpty description="まだローンがありません。右下の ＋ から登録できます。" />
    </section>

    <button type="button" class="fab" aria-label="ローンを登録" @click="router.push('/loans/new')">
      <AppIcon name="plus" :size="28" />
    </button>
  </div>
</template>

<style scoped>
.loans {
  font-variant-numeric: tabular-nums;
  padding-bottom: 88px; /* 右下の＋ボタンに、いちばん下のカードが隠れないように */
}

/* ---- 上の段 ---- */
.head-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 8px 12px;
  margin-bottom: 16px;
}

.sim-note {
  display: inline-flex;
  flex-wrap: wrap;
  align-items: center;
  color: var(--color-sub);
  font-size: 13px;
}

/* ---- 残高の合計（色の付いた帯） ---- */
.hero {
  margin-bottom: 16px;
  padding: 20px;
  border-radius: 14px;
  background: linear-gradient(135deg, #2f5d8a 0%, #1f3f63 100%);
  color: #fff;
}

.tile-head {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-bottom: 10px;
}

.tile-title {
  margin: 0;
  font-size: 16px;
  font-weight: 700;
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

.chip {
  margin-left: auto;
  padding: 2px 10px;
  border-radius: 999px;
  font-size: 12px;
  white-space: nowrap;
}

.icon-on-dark,
.chip-on-dark {
  background: rgba(255, 255, 255, 0.16);
  color: #fff;
}

.hero-number {
  font-size: 32px;
  font-weight: 700;
  line-height: 1.2;
}

.loading {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 8px;
  padding: 32px;
  color: var(--color-sub);
}

/* ---- ローンのカード（PC では2列） ---- */
.loan-grid {
  display: grid;
  gap: 12px;
  margin: 0;
  padding: 0;
  list-style: none;
}

@media (min-width: 768px) {
  .loan-grid {
    grid-template-columns: 1fr 1fr;
  }
}

.tile,
.loan-card {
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

.loan-card {
  display: flex;
  flex-direction: column;
  gap: 6px;
  width: 100%;
  height: 100%;
  padding: 16px 20px;
  color: inherit;
  text-align: left;
  transition:
    box-shadow 0.15s,
    transform 0.15s;
}

.loan-card:hover {
  box-shadow:
    0 2px 4px rgba(16, 24, 40, 0.06),
    0 8px 20px rgba(16, 24, 40, 0.1);
  transform: translateY(-1px);
}

/* 完済したローンは、薄くして目立たなくする */
.loan-card.ended {
  opacity: 0.6;
}

.loan-top {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-bottom: 4px;
}

.kind-box {
  display: inline-flex;
  flex: none;
  align-items: center;
  justify-content: center;
  width: 38px;
  height: 38px;
  border-radius: 10px;
  background: #fdf1e5;
  color: #d9822b;
}

.loan-name {
  flex: 1;
  min-width: 0;
  overflow: hidden;
  font-weight: 700;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.chevron {
  color: #a8b3c0;
}

.balance-label {
  color: var(--color-sub);
  font-size: 12px;
}

.balance {
  margin-top: -4px;
  font-size: 24px;
  font-weight: 700;
}

.loan-bottom {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  gap: 4px 8px;
  color: var(--color-sub);
  font-size: 13px;
}

.loan-bottom strong {
  color: #1e8e3e;
}

/* ---- 右下の＋ボタン（収支一覧と同じ） ---- */
.fab {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  box-shadow: 0 6px 16px rgba(47, 93, 138, 0.4);
  transition:
    transform 0.15s,
    background-color 0.15s;
}

.fab:hover {
  background: var(--color-primary-dark);
  transform: translateY(-2px);
}
</style>
