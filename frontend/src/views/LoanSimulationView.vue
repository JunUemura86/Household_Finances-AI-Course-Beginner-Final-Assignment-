<script setup lang="ts">
// SC-13 繰上返済の試算（F-29、D-4 3-9・4-8）：期間短縮型と返済額軽減型を比べる。結果は保存しない
// 計算はサーバー（API-65）が行う。入力の確かめ（金額が残高以上・時期が範囲外）もサーバーが行う
import { computed, onMounted, ref } from 'vue'
import { NAlert, NButton, NDatePicker, NInput, NSelect } from 'naive-ui'
import AppIcon from '@/components/AppIcon.vue'
import HelpButton from '@/components/HelpButton.vue'
import { asApiError } from '@/api/client'
import { fetchLoans, simulateLoan, type LoanListItem, type SimulationResult } from '@/api/loans'
import { addMonths, monthOf, today } from '@/utils/date'
import { formatMonth, formatYen } from '@/utils/format'
import { preventImeEnter } from '@/utils/ime'
import { parseInteger, toHalfWidthNumber } from '@/utils/number'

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

// ローンの選択欄（NSelect）の選択肢
const loanOptions = computed(() => activeLoans.value.map((l) => ({ label: l.label, value: l.id })))

/** 金額の欄から離れたときに、全角の数字を半角に書き換える（入力中は日本語入力の変換を邪魔しないよう書き換えない） */
function toHalfWidth(): void {
  amountText.value = toHalfWidthNumber(amountText.value)
}

/**
 * 結果の3つのカード。どれかを勧めないよう、3つとも同じ見た目にし、
 * それぞれのよさ（型の説明）を一言ずつ添える
 */
const cards = computed(() => {
  const r = result.value
  if (!r) return []
  return [
    {
      key: 'current',
      title: 'しない場合',
      term: null,
      saved: null,
      payoff: r.current.payoff_month,
      monthly: r.current.monthly_payment,
      merit: '手元のお金を残せる',
    },
    {
      key: 'shorten',
      title: '期間短縮型',
      term: 'shorten' as const,
      saved: r.shorten.interest_saved,
      payoff: r.shorten.payoff_month,
      monthly: r.shorten.monthly_payment,
      merit: '毎月の返済はそのままで、完済が早くなる',
    },
    {
      key: 'reduce',
      title: '返済額軽減型',
      term: 'reduce' as const,
      saved: r.reduce.interest_saved,
      payoff: r.reduce.payoff_month,
      monthly: r.reduce.monthly_payment,
      merit: '完済の時期はそのままで、毎月の返済が減る',
    },
  ]
})
</script>

<template>
  <div class="simulation">
    <RouterLink v-slot="{ navigate }" to="/loans" custom>
      <NButton text size="large" class="back-link" @click="navigate">
        <template #icon><AppIcon name="chevronLeft" /></template>
        ローン一覧へ戻る
      </NButton>
    </RouterLink>

    <!-- 試算の条件 -->
    <form class="tile" novalidate @submit.prevent="run" @keydown.enter="preventImeEnter">
      <header class="tile-head">
        <span class="icon icon-blue" aria-hidden="true"><AppIcon name="chart" /></span>
        <h2 class="tile-title">繰上返済の試算</h2>
      </header>
      <p class="sub-text intro">
        繰上返済<HelpButton
          term="prepayment"
        />をしたら、利息がいくら減るか・返済がどう変わるかを、2つのやり方で比べます。
      </p>

      <div class="inputs">
        <div class="field">
          <span id="sim-loan-label" class="field-label">ローン</span>
          <NSelect
            :value="loanId || null"
            :options="loanOptions"
            size="large"
            placeholder="返済中のローンがありません"
            :disabled="!activeLoans.length"
            aria-labelledby="sim-loan-label"
            @update:value="(v: number | null) => (loanId = v ?? 0)"
          />
        </div>
        <div class="field">
          <label for="sim-amount">金額</label>
          <NInput
            v-model:value="amountText"
            size="large"
            class="amount-input"
            :input-props="{ id: 'sim-amount', inputmode: 'numeric' }"
            @blur="toHalfWidth"
          >
            <template #suffix>円</template>
          </NInput>
        </div>
        <div class="field">
          <label for="sim-month">時期</label>
          <NDatePicker
            v-model:formatted-value="month"
            type="month"
            value-format="yyyy-MM"
            format="yyyy年M月"
            size="large"
            input-readonly
            :input-props="{ id: 'sim-month' }"
          />
        </div>
      </div>

      <NAlert v-if="error" type="error" role="alert" class="alert">{{ error }}</NAlert>
      <div class="form-buttons">
        <span />
        <NButton
          type="primary"
          size="large"
          attr-type="submit"
          class="run-button"
          :loading="sending"
          :disabled="sending || !selected"
        >
          試算する
        </NButton>
      </div>
    </form>

    <!-- 試算の結果：3つのカードで比べる（どれかを勧めないよう、同じ見た目にする） -->
    <section v-if="result" class="result" aria-labelledby="result-title">
      <h2 id="result-title" class="result-title">試算の結果</h2>
      <ul class="compare-grid">
        <li v-for="c in cards" :key="c.key" class="compare-card">
          <h3 class="card-title">{{ c.title }}<HelpButton v-if="c.term" :term="c.term" /></h3>
          <dl class="compare-list">
            <div>
              <dt>減る利息</dt>
              <dd :class="{ good: c.saved !== null }">
                {{ c.saved === null ? '－' : formatYen(c.saved) }}
              </dd>
            </div>
            <div>
              <dt>完済</dt>
              <dd>{{ monthText(c.payoff) }}</dd>
            </div>
            <div>
              <dt>毎月の返済</dt>
              <dd>{{ formatYen(c.monthly) }}</dd>
            </div>
          </dl>
          <p class="merit">{{ c.merit }}</p>
        </li>
      </ul>
      <p class="sub-text result-note">
        「毎月分」の繰上返済として試算しています。<template
          v-if="selected?.rate_type === 'variable'"
          >変動金利のローンは、今の金利がこの先も続くと仮定した試算です。</template
        >結果は保存しません。
      </p>
    </section>
  </div>
</template>

<style scoped>
.simulation {
  font-variant-numeric: tabular-nums;
}

.back-link {
  min-height: 44px;
  margin-bottom: 8px;
}

/* ---- カード（ホームと同じ見た目） ---- */
.tile,
.compare-card {
  border: 1px solid #e6eaf0;
  border-radius: 14px;
  background: #fff;
  box-shadow:
    0 1px 2px rgba(16, 24, 40, 0.04),
    0 4px 12px rgba(16, 24, 40, 0.06);
}

.tile {
  padding: 20px;
  margin-bottom: 20px;
}

.tile-head {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-bottom: 8px;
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

.icon-blue {
  background: var(--color-primary-light);
  color: var(--color-primary);
}

.intro {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  margin: 0 0 16px;
}

/* 条件の入力：PC では3つ横に並べる */
.inputs {
  display: grid;
  gap: 0 16px;
}

@media (min-width: 768px) {
  .inputs {
    grid-template-columns: 1.4fr 1fr 1fr;
  }
}

.field-label {
  display: flex;
  align-items: center;
}

.amount-input :deep(input) {
  font-weight: 700;
  text-align: right;
}

.alert {
  margin-bottom: 8px;
}

.form-buttons {
  margin-top: 8px;
}

.run-button {
  min-width: 140px;
}

/* ---- 結果 ---- */
.result-title {
  margin: 0 0 12px;
  font-size: 18px;
}

.compare-grid {
  display: grid;
  gap: 12px;
  margin: 0;
  padding: 0;
  list-style: none;
}

@media (min-width: 768px) {
  .compare-grid {
    grid-template-columns: repeat(3, 1fr);
  }
}

.compare-card {
  display: flex;
  flex-direction: column;
  padding: 16px 20px;
}

.card-title {
  display: flex;
  align-items: center;
  margin: 0 0 8px;
  font-size: 16px;
  font-weight: 700;
}

.compare-list {
  margin: 0;
}

.compare-list > div {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 8px;
  padding: 8px 0;
  border-bottom: 1px solid #eef1f5;
}

.compare-list dt {
  color: var(--color-sub);
  font-size: 13px;
}

.compare-list dd {
  margin: 0;
  font-size: 17px;
  font-weight: 700;
}

.compare-list dd.good {
  color: var(--color-income);
  font-size: 20px;
}

.merit {
  margin: 12px 0 0;
  padding: 8px 12px;
  border-radius: 8px;
  background: #f6f9fc;
  color: var(--color-sub);
  font-size: 13px;
}

.result-note {
  margin: 12px 4px 0;
}
</style>
