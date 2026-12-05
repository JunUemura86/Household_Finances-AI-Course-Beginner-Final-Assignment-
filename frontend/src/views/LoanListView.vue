<script setup lang="ts">
// SC-11 ローン一覧（F-28、D-4 3-8）
// 残高・進み具合・完済予定・残高の合計は、サーバー（API-51）が計算した値を出す
import { onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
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
</script>

<template>
  <div class="card total">
    残高の合計（返済中）
    <strong>{{ formatYen(total) }}</strong>
  </div>

  <p v-if="loading" class="sub-text">読み込み中…</p>
  <p v-else-if="loadError" class="field-error" role="alert">{{ loadError }}</p>
  <ul v-else-if="loans.length" class="list">
    <li v-for="loan in loans" :key="loan.id">
      <button type="button" class="list-row loan-row" @click="router.push(`/loans/${loan.id}`)">
        <span class="loan-top">
          <strong>{{ loan.label }}</strong>
          <span v-if="!loan.is_active" class="badge ended">完済</span>
        </span>
        <span class="loan-balance">残高 {{ formatYen(loan.balance) }}</span>
        <span
          class="bar"
          role="progressbar"
          :aria-valuenow="loan.progress_rate"
          aria-valuemin="0"
          aria-valuemax="100"
          :aria-label="`${loan.label}の返済の進み具合`"
        >
          <span class="bar-fill" :style="{ width: `${loan.progress_rate}%` }" />
        </span>
        <span class="loan-bottom sub-text">
          <span>{{ loan.progress_rate }}% 返済済み</span>
          <span>完済予定 {{ monthText(loan.payoff_month) }}</span>
        </span>
      </button>
    </li>
  </ul>
  <div v-else class="card">まだローンがありません。右下の ＋ から登録できます。</div>

  <div class="bottom-actions">
    <RouterLink to="/loans/simulation" class="button sim-link">繰上返済の試算</RouterLink>
    <span class="sub-text"
      >繰上返済<HelpButton term="prepayment" />をしたら利息がいくら減るかを比べられます</span
    >
  </div>

  <button type="button" class="fab" aria-label="ローンを登録" @click="router.push('/loans/new')">
    ＋
  </button>
</template>

<style scoped>
.total {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  gap: 4px 12px;
  margin-bottom: 12px;
}

.total strong {
  font-size: 20px;
}

.loan-row {
  flex-direction: column;
  align-items: stretch;
  gap: 4px;
  padding: 12px 16px;
}

.loan-top {
  display: flex;
  align-items: center;
  gap: 8px;
}

.badge.ended {
  background: var(--color-bg);
  color: var(--color-sub);
}

.bar {
  display: block;
  height: 10px;
  border-radius: 5px;
  background: var(--color-bg);
  overflow: hidden;
}

.bar-fill {
  display: block;
  height: 100%;
  border-radius: 5px;
  background: var(--color-primary);
}

.loan-bottom {
  display: flex;
  justify-content: space-between;
}

.bottom-actions {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px 12px;
  margin: 16px 0 88px;
}

.sim-link {
  display: inline-flex;
  align-items: center;
  text-decoration: none;
}

.bottom-actions .sub-text {
  display: inline-flex;
  flex-wrap: wrap;
  align-items: center;
}
</style>
