<script setup lang="ts">
// SC-13 繰上返済の試算（F-29、D-4 3-9・4-8）：期間短縮型と返済額軽減型を比べる。結果は保存しない
// 計算はサーバー（API-65）が行う。入力の確かめ（金額が残高以上・時期が範囲外）もサーバーが行う
import { computed, onMounted, ref } from 'vue'
import HelpButton from '@/components/HelpButton.vue'
import { vHalfWidthNumber } from '@/components/halfWidthNumber'
import { asApiError } from '@/api/client'
import { fetchLoans, simulateLoan, type LoanListItem, type SimulationResult } from '@/api/loans'
import { addMonths, monthOf, today } from '@/utils/date'
import { formatMonth, formatYen } from '@/utils/format'
import { preventImeEnter } from '@/utils/ime'
import { parseInteger } from '@/utils/number'

// 試算できるのは返済中のローン
const loans = ref<LoanListItem[]>([])
const activeLoans = computed(() => loans.value.filter((l) => l.is_active))
const loanId = ref(0)
const amountText = ref('1000000')
const month = ref(addMonths(monthOf(today()), 4))
const result = ref<SimulationResult | null>(null)
const error = ref('')
const sending = ref(false)

onMounted(async () => {
  try {
    loans.value = (await fetchLoans()).loans
    loanId.value = activeLoans.value[0]?.id ?? 0
  } catch (e) {
    error.value = asApiError(e).message
  }
})

const selected = computed(() => loans.value.find((l) => l.id === loanId.value))

async function run(): Promise<void> {
  result.value = null
  if (!selected.value) {
    error.value = 'ローンを選んでください'
    return
  }
  sending.value = true
  try {
    // 数として読めなければ入力した文字のまま送り、サーバーに間違いを返してもらう
    const amount = parseInteger(amountText.value) ?? amountText.value.trim()
    result.value = await simulateLoan(selected.value.id, amount, month.value)
    error.value = ''
  } catch (e) {
    error.value = asApiError(e).message
  } finally {
    sending.value = false
  }
}

const monthText = (m: string | null) => (m ? formatMonth(m) : '－')
</script>

<template>
  <RouterLink to="/loans" class="back-link">← ローン一覧へ戻る</RouterLink>

  <form class="card section" novalidate @submit.prevent="run" @keydown.enter="preventImeEnter">
    <p class="sub-text intro">
      繰上返済<HelpButton
        term="prepayment"
      />をしたら、利息がいくら減るか・返済がどう変わるかを、2つのやり方で比べます。
    </p>
    <div class="field">
      <label for="sim-loan">ローン</label>
      <select id="sim-loan" v-model.number="loanId">
        <option v-for="l in activeLoans" :key="l.id" :value="l.id">{{ l.label }}</option>
      </select>
    </div>
    <div class="field">
      <label for="sim-amount">金額（円）</label>
      <input
        id="sim-amount"
        v-model="amountText"
        v-half-width-number
        type="text"
        inputmode="numeric"
      />
    </div>
    <div class="field">
      <label for="sim-month">時期</label>
      <input id="sim-month" v-model="month" type="month" />
    </div>
    <p v-if="!activeLoans.length && !error" class="sub-text">返済中のローンがありません。</p>
    <p v-if="error" class="field-error" role="alert">{{ error }}</p>
    <div class="form-buttons">
      <span />
      <button type="submit" class="primary" :disabled="sending || !selected">試算する</button>
    </div>
  </form>

  <section v-if="result" class="card section">
    <h2 class="section-title">試算の結果</h2>
    <div class="table-wrap">
      <table class="compare">
        <thead>
          <tr>
            <th />
            <th>しない場合</th>
            <th>期間短縮型<HelpButton term="shorten" /></th>
            <th>返済額軽減型<HelpButton term="reduce" /></th>
          </tr>
        </thead>
        <tbody>
          <tr>
            <th>減る利息</th>
            <td>－</td>
            <td class="good">{{ formatYen(result.shorten.interest_saved) }}</td>
            <td class="good">{{ formatYen(result.reduce.interest_saved) }}</td>
          </tr>
          <tr>
            <th>完済</th>
            <td>{{ monthText(result.current.payoff_month) }}</td>
            <td>{{ monthText(result.shorten.payoff_month) }}</td>
            <td>{{ monthText(result.reduce.payoff_month) }}</td>
          </tr>
          <tr>
            <th>毎月の返済</th>
            <td>{{ formatYen(result.current.monthly_payment) }}</td>
            <td>{{ formatYen(result.shorten.monthly_payment) }}</td>
            <td>{{ formatYen(result.reduce.monthly_payment) }}</td>
          </tr>
        </tbody>
      </table>
    </div>
    <p class="sub-text">
      「毎月分」の繰上返済として試算しています。<template v-if="selected?.rate_type === 'variable'"
        >変動金利のローンは、今の金利がこの先も続くと仮定した試算です。</template
      >結果は保存しません。
    </p>
  </section>
</template>

<style scoped>
.back-link {
  display: inline-flex;
  align-items: center;
  min-height: 44px;
  margin-bottom: 8px;
}

.section {
  margin-bottom: 16px;
}

.intro {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  margin-top: 0;
}

.section-title {
  margin: 0 0 8px;
  font-size: 16px;
}

.table-wrap {
  overflow-x: auto;
}

.compare {
  width: 100%;
  border-collapse: collapse;
  white-space: nowrap;
}

.compare th,
.compare td {
  padding: 8px;
  border-bottom: 1px solid var(--color-border);
  text-align: right;
}

.compare th:first-child {
  text-align: left;
  color: var(--color-sub);
  font-weight: 400;
}

.compare thead th {
  font-size: 14px;
}

.compare .good {
  color: var(--color-income);
  font-weight: 700;
}
</style>
