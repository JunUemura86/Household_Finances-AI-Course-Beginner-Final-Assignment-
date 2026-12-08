<script setup lang="ts">
// SC-12 ローンの詳細・登録・編集（別の画面）（F-24〜F-28、F-34、D-4 3-8・4-7）
// タブ：概要・金利・返済予定表・繰上返済。[編集] で借入条件の入力欄に切り替わる
// 返済予定表・概要はサーバーが計算した結果を表示する（画面では計算しない：D-6 4-1）
// 入力の確かめはサーバーが行い、間違いは項目の横に出す（D-4 1-5）
import { computed, onMounted, reactive, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import {
  NAlert,
  NButton,
  NDatePicker,
  NEmpty,
  NInput,
  NProgress,
  NRadioButton,
  NRadioGroup,
  NSelect,
  NSpin,
  NSwitch,
  NTable,
  NTag,
} from 'naive-ui'
import AppIcon from '@/components/AppIcon.vue'
import HelpButton from '@/components/HelpButton.vue'
import { confirmDialog } from '@/components/useConfirm'
import { showToast } from '@/components/useToast'
import { asApiError } from '@/api/client'
import {
  createLoan,
  deleteLoan,
  fetchLoan,
  updateLoan,
  type LoanDetail,
  type LoanInput,
} from '@/api/loans'
import { fetchAccounts, fetchMembers } from '@/api/settings'
import {
  loanTypeLabels,
  prepayTargetLabels,
  prepayTypeLabels,
  rateTypeLabels,
  repaymentMethodLabels,
  type LoanType,
  type RateType,
  type RepaymentMethod,
} from '@/types/codes'
import type { Account, Member } from '@/types/models'
import { addMonths, monthOf, today } from '@/utils/date'
import { formatMonth, formatYen } from '@/utils/format'
import { preventImeEnter } from '@/utils/ime'
import { parseInteger, toHalfWidthNumber } from '@/utils/number'
import LoanItemDialog from './LoanItemDialog.vue'

const route = useRoute()
const router = useRouter()

// 新しく登録して保存すると住所が /loans/:id に変わるが、画面の部品は使い回されるので、住所を見てその都度決める
const isNew = computed(() => route.path === '/loans/new')
const editing = ref(isNew.value)
const thisMonth = monthOf(today())

// ---- 読み込み ----
const loan = ref<LoanDetail | null>(null)
const loading = ref(!isNew.value)
const loadError = ref('')
const notFound = ref(false)

// 入力欄の選択肢（名義人・返済口座）
const members = ref<Member[]>([])
const accounts = ref<Account[]>([])

onMounted(async () => {
  if (!isNew.value) {
    try {
      loan.value = await fetchLoan(Number(route.params.id))
    } catch (e) {
      const error = asApiError(e)
      if (error.status === 404) notFound.value = true
      else loadError.value = error.message
    } finally {
      loading.value = false
    }
  }
  try {
    ;[members.value, accounts.value] = await Promise.all([fetchMembers(), fetchAccounts()])
  } catch (e) {
    errors.value = { form: asApiError(e).message }
  }
})

// ---- 表示 ----

type Tab = 'summary' | 'rates' | 'schedule' | 'prepayments'
const tabs: { key: Tab; label: string }[] = [
  { key: 'summary', label: '概要' },
  { key: 'rates', label: '金利' },
  { key: 'schedule', label: '返済予定表' },
  { key: 'prepayments', label: '繰上返済' },
]
const tab = ref<Tab>('summary')

const summary = computed(() => loan.value?.summary ?? null)
const schedule = computed(() => loan.value?.schedule ?? [])
// 金利はサーバーが適用開始月の順に返す
const sortedRates = computed(() => loan.value?.rates ?? [])

// 返済予定表は、最初は今月から12か月分。「すべて表示」で完済までの全部（D-3 SC-12）
// サーバーには頼み直さず、受け取った全部の中で表示を広げるだけ（D-4 3-8）
const showAll = ref(false)
const visibleRows = computed(() => {
  if (showAll.value) return schedule.value
  const start = Math.max(
    0,
    schedule.value.findIndex((r) => r.month >= thisMonth),
  )
  return schedule.value.slice(start, start + 12)
})
const hasUnpaid = computed(() => schedule.value.some((r) => r.unpaid_interest > 0))

const monthText = (month: string | null) => (month ? formatMonth(month) : '－')

/** 今月の返済のうち、元金の割合（元金と利息の横棒に使う） */
const principalRate = computed(() => {
  const m = summary.value?.this_month
  if (!m || m.payment <= 0) return 0
  return Math.round((m.principal / m.payment) * 100)
})

// 今の金利（いちばん新しく始まった金利）の行を目立たせる
const currentRateId = computed(() => {
  const started = sortedRates.value.filter((r) => r.start_month <= thisMonth)
  return started.length ? started[started.length - 1].id : null
})

// 金利・上書き・繰上返済の登録・修正（LoanItemDialog）
const itemDialog = ref<{ kind: 'rate' | 'override' | 'prepayment'; itemId: number | null } | null>(
  null,
)

/** 金利・上書き・繰上返済を保存したら、サーバーが計算し直した詳細でそのまま画面を新しくする */
function onItemSaved(updated: LoanDetail): void {
  loan.value = updated
  itemDialog.value = null
}

// ---- 借入条件の登録・編集（F-24） ----

const form = reactive({
  label: '',
  loan_type: 'housing' as LoanType,
  lender: '',
  member_id: 0,
  account_id: 0,
  payDayText: '',
  principalText: '',
  base_month: addMonths(thisMonth, -1),
  baseBalanceText: '',
  final_month: '',
  repayment_method: 'equal_payment' as RepaymentMethod,
  rate_type: 'variable' as RateType,
  five_year_rule: true,
  next_review_month: '',
  bonus_month_1: 0,
  bonus_month_2: 0,
  baseBonusText: '',
  firstRateText: '',
  is_active: true,
})
const errors = ref<Record<string, string>>({})

function loadForm(): void {
  const l = loan.value
  if (!l) return
  Object.assign(form, {
    label: l.label,
    loan_type: l.loan_type,
    lender: l.lender,
    member_id: l.member_id,
    account_id: l.account_id,
    payDayText: String(l.pay_day),
    principalText: String(l.original_principal),
    base_month: l.base_month,
    baseBalanceText: String(l.base_balance),
    final_month: l.final_month,
    repayment_method: l.repayment_method,
    rate_type: l.rate_type,
    five_year_rule: l.five_year_rule,
    next_review_month: l.next_review_month ?? '',
    bonus_month_1: l.bonus_month_1 ?? 0,
    bonus_month_2: l.bonus_month_2 ?? 0,
    baseBonusText: l.base_bonus_balance ? String(l.base_bonus_balance) : '',
    is_active: l.is_active,
  })
  errors.value = {}
}

// カーローンのときは、住宅ローン用の項目（5年ルール・125%ルール、返済方法の選択）を出さない
const isCar = computed(() => form.loan_type === 'car')

// 5年ルールは、変動金利・元利均等のときだけ選べる（カーローンでは使わない）
const canUseFiveYearRule = computed(
  () => !isCar.value && form.rate_type === 'variable' && form.repayment_method === 'equal_payment',
)
const hasBonus = computed(() => form.bonus_month_1 > 0)

/**
 * ローンの種類を選び直したとき。カーローンなら、返済方法は元利均等・5年ルールなしにする。
 * 金利のタイプは、マイカーローンに多い固定を最初に選んでおく（変動に変えることもできる）。
 * 画面を開いたとき（保存済みの値を入れたとき）には動かないよう、watch ではなく選んだときだけ動かす
 */
function onLoanTypeChange(value: LoanType): void {
  form.loan_type = value
  if (value !== 'car') return
  form.repayment_method = 'equal_payment'
  form.rate_type = 'fixed'
  form.five_year_rule = false
}

// 毎月分とボーナス分の残高の合計。銀行の表の「返済後残高」（合計で書いてある）と比べられるように出す
const baseTotal = computed(() => {
  const monthly = parseInteger(form.baseBalanceText)
  const bonus = parseInteger(form.baseBonusText) ?? 0
  return monthly === null ? null : monthly + bonus
})

// 返済口座の選択肢は使用中のもの。このローンにすでに付いている消した口座も、そのまま選べるように出す
const accountOptions = computed(() => {
  const options = accounts.value.map((a) => ({ id: a.id, label: `${a.bank_name} ${a.label}` }))
  const l = loan.value
  if (l && !options.some((a) => a.id === l.account_id)) {
    options.push({ id: l.account_id, label: l.account_label })
  }
  return options
})

// 選択欄（NSelect）の選択肢。まだ選んでいない（0）ときは、画面で `|| null` を付けて渡し「選ぶ」の案内を出す
const accountSelectOptions = computed(() =>
  accountOptions.value.map((a) => ({ label: a.label, value: a.id })),
)
const monthChoices = Array.from({ length: 12 }, (_, i) => ({ label: `${i + 1}月`, value: i + 1 }))
const bonus1Options = [{ label: 'なし', value: 0 }, ...monthChoices]
const bonus2Options = [{ label: '2回目なし', value: 0 }, ...monthChoices]

type TextKey =
  'payDayText' | 'principalText' | 'baseBalanceText' | 'baseBonusText' | 'firstRateText'
/** 数字の欄から離れたときに、全角の数字を半角に書き換える（入力中は日本語入力の変換を邪魔しないよう書き換えない） */
function toHalfWidth(key: TextKey): void {
  form[key] = toHalfWidthNumber(form[key])
}

// 間違いがある欄は、枠を赤くする
const statusOf = (key: string) => (errors.value[key] ? 'error' : undefined)

function startEdit(): void {
  loadForm()
  editing.value = true
}

function cancelEdit(): void {
  if (isNew.value) void router.push('/loans')
  else editing.value = false
}

/** 空なら null、数として読めればその数、読めなければ入力した文字のまま（サーバーに間違いを返してもらう） */
const toNumber = (text: string): number | string | null =>
  parseInteger(text) ?? (text.trim() || null)

function toInput(): LoanInput {
  const fiveYear = canUseFiveYearRule.value && form.five_year_rule
  const input: LoanInput = {
    member_id: form.member_id,
    account_id: form.account_id,
    label: form.label.trim(),
    loan_type: form.loan_type,
    lender: form.lender.trim(),
    original_principal: toNumber(form.principalText),
    final_month: form.final_month,
    base_month: form.base_month,
    base_balance: toNumber(form.baseBalanceText),
    base_bonus_balance: hasBonus.value ? (toNumber(form.baseBonusText) ?? 0) : 0,
    repayment_method: isCar.value ? 'equal_payment' : form.repayment_method,
    rate_type: form.rate_type,
    five_year_rule: fiveYear,
    next_review_month: fiveYear ? form.next_review_month || null : null,
    pay_day: toNumber(form.payDayText),
    bonus_month_1: form.bonus_month_1 || null,
    bonus_month_2: hasBonus.value ? form.bonus_month_2 || null : null,
    is_active: form.is_active,
  }
  // 起点の月の金利は、新しく登録するときだけ送る（金利の変更履歴の最初の1行になる：T-17）
  if (isNew.value) input.rate = toHalfWidthNumber(form.firstRateText) || null
  return input
}

// サーバーの項目名を、画面の欄に合わせる
const fieldOfScreen: Record<string, string> = {
  member_id: 'member',
  account_id: 'account',
  pay_day: 'payDay',
  original_principal: 'principal',
  base_month: 'base',
  base_balance: 'baseBalance',
  final_month: 'final',
  next_review_month: 'review',
  five_year_rule: 'review',
  base_bonus_balance: 'bonus',
  bonus_month_1: 'bonus',
  bonus_month_2: 'bonus',
  initial_rate: 'rate',
}

// 保存・削除の途中は、ボタンを押せないようにする（二重に保存しないため）
const sending = ref(false)

function toErrors(e: unknown): Record<string, string> {
  const result: Record<string, string> = {}
  for (const item of asApiError(e).errors) {
    const key = item.field ? (fieldOfScreen[item.field] ?? item.field) : 'form'
    result[key] ??= item.message
  }
  return result
}

async function save(): Promise<void> {
  sending.value = true
  try {
    const input = toInput()
    const current = loan.value
    const wasNew = isNew.value
    const saved = current && !wasNew ? await updateLoan(current.id, input) : await createLoan(input)
    loan.value = saved
    editing.value = false
    errors.value = {}
    showToast('保存しました')
    if (wasNew) void router.replace(`/loans/${saved.id}`)
  } catch (e) {
    errors.value = toErrors(e)
  } finally {
    sending.value = false
  }
}

async function remove(): Promise<void> {
  const l = loan.value
  if (!l) return
  const ok = await confirmDialog(
    `「${l.label}」を消しますか？\n金利・上書き・繰上返済の記録も一緒に消えます。完済したときは、消さずに「返済中」をオフにしてください。`,
    { okLabel: '消す', danger: true },
  )
  if (!ok) return
  sending.value = true
  try {
    await deleteLoan(l.id)
    showToast('消しました')
    void router.push('/loans')
  } catch (e) {
    errors.value = toErrors(e)
  } finally {
    sending.value = false
  }
}
</script>

<template>
  <RouterLink v-slot="{ navigate }" to="/loans" custom>
    <NButton text size="large" class="back-link" @click="navigate">
      <template #icon><AppIcon name="chevronLeft" /></template>
      ローン一覧へ戻る
    </NButton>
  </RouterLink>

  <div v-if="loading" class="loading">
    <NSpin size="small" />
    <span>読み込み中…</span>
  </div>
  <section v-else-if="notFound" class="tile">
    <NEmpty description="このローンは見つかりません。" />
  </section>
  <NAlert v-else-if="loadError" type="error" role="alert">{{ loadError }}</NAlert>

  <!-- 詳細の表示 -->
  <div v-else-if="!editing && loan && summary" class="detail-view">
    <!-- 上：名前・種類・状態・編集ボタン -->
    <header class="detail-head">
      <span class="head-icon" :class="{ ended: !loan.is_active }" aria-hidden="true">
        <AppIcon name="house" :size="26" />
      </span>
      <div class="head-text">
        <h2 class="head-title">{{ loan.label }}</h2>
        <div class="head-tags">
          <NTag size="small" round :bordered="false" type="warning"
            >{{ loanTypeLabels[loan.loan_type] }}ローン</NTag
          >
          <NTag v-if="!loan.is_active" size="small" round :bordered="false">完済</NTag>
          <span class="head-sub">{{ loan.lender }}</span>
        </div>
      </div>
      <NButton secondary size="large" class="edit-button" @click="startEdit">
        <template #icon><AppIcon name="edit" /></template>
        編集
      </NButton>
    </header>

    <!-- タブ（見た目は共通のタブ PillTabs と同じ。画面の中で切り替えるだけなので、ここで作る） -->
    <nav class="tabs" aria-label="ローンの情報">
      <button
        v-for="t in tabs"
        :key="t.key"
        type="button"
        class="tab"
        :class="{ active: tab === t.key }"
        :aria-pressed="tab === t.key"
        @click="tab = t.key"
      >
        {{ t.label }}
      </button>
    </nav>

    <!-- 概要 -->
    <template v-if="tab === 'summary'">
      <section class="key-facts" aria-label="残高と今月の返済">
        <div class="fact fact-hero">
          <span class="fact-label">残高</span>
          <span class="fact-number">{{ formatYen(summary.balance) }}</span>
          <NProgress
            type="line"
            status="success"
            :percentage="summary.progress_rate"
            :show-indicator="false"
            :height="8"
            :border-radius="4"
            :rail-color="'rgba(255, 255, 255, 0.2)'"
            :color="'#ffffff'"
            aria-label="返済の進み具合"
          />
          <span class="fact-sub">{{ summary.progress_rate }}% 返済済み</span>
        </div>
        <div class="fact">
          <span class="fact-label">今月の返済</span>
          <template v-if="summary.this_month">
            <span class="fact-number">{{ formatYen(summary.this_month.payment) }}</span>
            <!-- 元金と利息の割合を、2色の横棒で見せる -->
            <span class="split-bar" aria-hidden="true">
              <span class="split-principal" :style="{ width: `${principalRate}%` }" />
            </span>
            <span class="breakdown">
              <span class="legend legend-principal" aria-hidden="true" />元金<HelpButton
                term="principal"
              />{{ formatYen(summary.this_month.principal) }}
              <span class="legend legend-interest" aria-hidden="true" />利息<HelpButton
                term="interest"
              />{{ formatYen(summary.this_month.interest) }}
            </span>
          </template>
          <span v-else class="fact-none">－</span>
        </div>
        <div class="fact">
          <span class="fact-label">完済予定<HelpButton term="payoff_month" /></span>
          <span class="fact-number">{{ monthText(summary.payoff_month) }}</span>
          <span class="fact-sub"
            >今の金利 <strong>{{ summary.current_rate }}%</strong>（{{
              rateTypeLabels[loan.rate_type]
            }}）<HelpButton :term="loan.rate_type === 'variable' ? 'variable_rate' : 'fixed_rate'"
          /></span>
        </div>
      </section>

      <section class="tile" aria-labelledby="conditions-title">
        <header class="tile-head">
          <span class="icon icon-blue" aria-hidden="true"><AppIcon name="book" /></span>
          <h3 id="conditions-title" class="tile-title">借入条件</h3>
        </header>
        <dl class="detail-list">
          <div>
            <dt>返済方法</dt>
            <dd>
              {{ repaymentMethodLabels[loan.repayment_method]
              }}<HelpButton :term="loan.repayment_method" />
            </dd>
          </div>
          <div>
            <dt>5年ルール<HelpButton term="five_year_rule" /></dt>
            <dd>
              {{ loan.five_year_rule ? 'あり' : 'なし' }}
              <span v-if="loan.five_year_rule" class="sub-text"
                >（125%ルール<HelpButton term="rule_125" />もあり。次の見直し
                {{ monthText(loan.next_review_month) }}）</span
              >
            </dd>
          </div>
          <div>
            <dt>借入額</dt>
            <dd>{{ formatYen(loan.original_principal) }}</dd>
          </div>
          <div>
            <dt>金融機関</dt>
            <dd>{{ loan.lender }}（{{ loanTypeLabels[loan.loan_type] }}ローン）</dd>
          </div>
          <div>
            <dt>名義人</dt>
            <dd>{{ loan.member_name }}</dd>
          </div>
          <div>
            <dt>返済口座</dt>
            <dd>{{ loan.account_label }}（毎月{{ loan.pay_day }}日）</dd>
          </div>
          <div>
            <dt>計算の起点<HelpButton term="base_month" /></dt>
            <dd>
              {{ formatMonth(loan.base_month) }}の返済後の残高 {{ formatYen(loan.base_balance) }}
            </dd>
          </div>
          <div>
            <dt>ボーナス返済<HelpButton term="bonus_repayment" /></dt>
            <dd>
              {{
                loan.bonus_month_1
                  ? `${loan.bonus_month_1}月・${loan.bonus_month_2 ?? '－'}月`
                  : 'なし'
              }}
            </dd>
          </div>
        </dl>
      </section>
    </template>

    <!-- 金利 -->
    <section v-else-if="tab === 'rates'" class="tile">
      <header class="tile-head">
        <span class="icon icon-orange" aria-hidden="true"><AppIcon name="chart" /></span>
        <h3 class="tile-title">金利の変化</h3>
      </header>
      <p class="sub-text note">
        金利が変わったら、銀行の通知を見て登録します。返済予定表は自動で計算し直します。行を押すと直せます。
      </p>
      <ul class="item-list">
        <li v-for="r in sortedRates" :key="r.id">
          <button
            type="button"
            class="item-row"
            :class="{ current: r.id === currentRateId }"
            @click="itemDialog = { kind: 'rate', itemId: r.id }"
          >
            <span class="item-main">
              <span>{{ formatMonth(r.start_month) }}から</span>
              <NTag v-if="r.id === currentRateId" size="small" round :bordered="false" type="info"
                >今の金利</NTag
              >
            </span>
            <strong class="item-value">{{ r.rate }}%</strong>
            <AppIcon name="chevronRight" :size="18" class="chevron" />
          </button>
        </li>
      </ul>
      <NButton
        dashed
        size="large"
        class="add-row"
        @click="itemDialog = { kind: 'rate', itemId: null }"
      >
        <template #icon><AppIcon name="plus" /></template>
        金利の変更を登録
      </NButton>
    </section>

    <!-- 返済予定表 -->
    <section v-else-if="tab === 'schedule'" class="tile">
      <header class="tile-head">
        <span class="icon icon-blue" aria-hidden="true"><AppIcon name="calendar" /></span>
        <h3 class="tile-title">返済予定表</h3>
        <span class="chip">{{
          showAll ? `すべて（${schedule.length}回分）` : '今月から12か月分'
        }}</span>
      </header>
      <p class="sub-text note">
        銀行と同じ決まり（ボーナス返済・5年ルールなども含む）で計算しています。銀行の返済予定表と1円ずれる月があれば、「返済額を上書き」で合わせてください。
      </p>
      <div class="table-wrap">
        <NTable size="small" class="schedule">
          <thead>
            <tr>
              <th>月</th>
              <th>返済額</th>
              <th>元金<HelpButton term="principal" /></th>
              <th>利息<HelpButton term="interest" /></th>
              <th v-if="hasUnpaid">未払利息<HelpButton term="unpaid_interest" /></th>
              <th>残高</th>
            </tr>
          </thead>
          <tbody>
            <tr v-for="r in visibleRows" :key="r.month" :class="{ current: r.month === thisMonth }">
              <td>
                {{ r.month.slice(0, 4) }}/{{ r.month.slice(5) }}
                <NTag v-if="r.month === thisMonth" size="tiny" round :bordered="false" type="info"
                  >今月</NTag
                >
                <NTag v-if="r.is_overridden" size="tiny" round :bordered="false">上書き</NTag>
              </td>
              <td>{{ formatYen(r.payment) }}</td>
              <td>{{ formatYen(r.principal) }}</td>
              <td>{{ formatYen(r.interest) }}</td>
              <td v-if="hasUnpaid">{{ formatYen(r.unpaid_interest) }}</td>
              <td>{{ formatYen(r.balance) }}</td>
            </tr>
          </tbody>
        </NTable>
      </div>
      <div class="schedule-buttons">
        <NButton secondary @click="showAll = !showAll">
          {{ showAll ? '今月から12か月分だけ表示' : `すべて表示（${schedule.length}回分）` }}
        </NButton>
        <NButton secondary @click="itemDialog = { kind: 'override', itemId: null }">
          <template #icon><AppIcon name="edit" /></template>
          返済額を上書き
        </NButton>
        <HelpButton term="override" />
      </div>
      <template v-if="loan.overrides.length">
        <h4 class="sub-title">上書きした返済額</h4>
        <ul class="item-list">
          <li v-for="o in loan.overrides" :key="o.id">
            <button
              type="button"
              class="item-row"
              @click="itemDialog = { kind: 'override', itemId: o.id }"
            >
              <span class="item-main">{{ formatMonth(o.start_month) }}から</span>
              <strong class="item-value">{{ formatYen(o.monthly_amount) }}</strong>
              <AppIcon name="chevronRight" :size="18" class="chevron" />
            </button>
          </li>
        </ul>
      </template>
    </section>

    <!-- 繰上返済 -->
    <section v-else class="tile">
      <header class="tile-head">
        <span class="icon icon-green" aria-hidden="true"><AppIcon name="check" /></span>
        <h3 class="tile-title">繰上返済の記録</h3>
      </header>
      <p class="sub-text note">
        実際にした繰上返済<HelpButton
          term="prepayment"
        />を記録すると、残高と返済予定表を計算し直します。行を押すと直せます。
      </p>
      <ul v-if="loan.prepayments.length" class="item-list">
        <li v-for="p in loan.prepayments" :key="p.id">
          <button
            type="button"
            class="item-row"
            @click="itemDialog = { kind: 'prepayment', itemId: p.id }"
          >
            <span class="item-main item-column">
              <span>{{ formatMonth(p.paid_month) }}</span>
              <span class="sub-text"
                >{{ prepayTypeLabels[p.prepay_type] }}・{{ prepayTargetLabels[p.target] }}
                {{ p.memo }}</span
              >
            </span>
            <strong class="item-value">{{ formatYen(p.amount) }}</strong>
            <AppIcon name="chevronRight" :size="18" class="chevron" />
          </button>
        </li>
      </ul>
      <NEmpty v-else size="small" description="まだ記録はありません。" class="empty" />
      <NButton
        dashed
        size="large"
        class="add-row"
        @click="itemDialog = { kind: 'prepayment', itemId: null }"
      >
        <template #icon><AppIcon name="plus" /></template>
        繰上返済を記録
      </NButton>
    </section>

    <LoanItemDialog
      v-if="itemDialog"
      :loan="loan"
      :kind="itemDialog.kind"
      :item-id="itemDialog.itemId"
      @close="itemDialog = null"
      @saved="onItemSaved"
    />
  </div>

  <!-- 借入条件の登録・編集 -->
  <form v-else class="edit-form" novalidate @submit.prevent="save" @keydown.enter="preventImeEnter">
    <header class="detail-head">
      <span class="head-icon" aria-hidden="true"><AppIcon name="edit" :size="24" /></span>
      <div class="head-text">
        <h2 class="head-title">{{ isNew ? 'ローンを登録' : '借入条件を編集' }}</h2>
        <span class="head-sub">銀行の契約書と返済予定表を見ながら入れます。</span>
      </div>
    </header>

    <div class="form-grid">
      <!-- 基本 -->
      <section class="tile" aria-labelledby="f-basic">
        <header class="tile-head">
          <span class="icon icon-orange" aria-hidden="true"><AppIcon name="house" /></span>
          <h3 id="f-basic" class="tile-title">基本</h3>
        </header>
        <div class="field">
          <label for="ln-label">呼び名</label>
          <NInput
            v-model:value="form.label"
            size="large"
            placeholder="例：住宅ローン（夫）"
            :status="statusOf('label')"
            :input-props="{ id: 'ln-label' }"
          />
          <span v-if="errors.label" class="field-error">{{ errors.label }}</span>
        </div>
        <div class="field">
          <span class="field-label">ローンの種類</span>
          <NRadioGroup
            :value="form.loan_type"
            size="large"
            class="wide-radio"
            aria-label="ローンの種類"
            @update:value="onLoanTypeChange"
          >
            <NRadioButton v-for="(label, key) in loanTypeLabels" :key="key" :value="key">{{
              label
            }}</NRadioButton>
          </NRadioGroup>
        </div>
        <div class="field">
          <label for="ln-lender">金融機関</label>
          <NInput
            v-model:value="form.lender"
            size="large"
            :status="statusOf('lender')"
            :input-props="{ id: 'ln-lender' }"
          />
          <span v-if="errors.lender" class="field-error">{{ errors.lender }}</span>
        </div>
        <div class="field">
          <span id="ln-member-label" class="field-label">名義人</span>
          <NRadioGroup
            :value="form.member_id || null"
            size="large"
            class="wide-radio"
            aria-labelledby="ln-member-label"
            @update:value="(v: number) => (form.member_id = v)"
          >
            <NRadioButton v-for="m in members" :key="m.id" :value="m.id">{{ m.name }}</NRadioButton>
          </NRadioGroup>
          <span v-if="errors.member" class="field-error">{{ errors.member }}</span>
        </div>
      </section>

      <!-- 返済の口座 -->
      <section class="tile" aria-labelledby="f-account">
        <header class="tile-head">
          <span class="icon icon-blue" aria-hidden="true"><AppIcon name="bank" /></span>
          <h3 id="f-account" class="tile-title">返済の口座</h3>
        </header>
        <div class="field">
          <span id="ln-account-label" class="field-label"
            >返済口座（固定費にも自動で登録されます）</span
          >
          <NSelect
            :value="form.account_id || null"
            :options="accountSelectOptions"
            size="large"
            placeholder="選ぶ"
            :status="statusOf('account')"
            aria-labelledby="ln-account-label"
            @update:value="(v: number | null) => (form.account_id = v ?? 0)"
          />
          <span v-if="errors.account" class="field-error">{{ errors.account }}</span>
        </div>
        <div class="field">
          <label for="ln-payday">返済日</label>
          <div class="inline">
            <NInput
              v-model:value="form.payDayText"
              size="large"
              class="number-input short"
              :status="statusOf('payDay')"
              :input-props="{ id: 'ln-payday', inputmode: 'numeric' }"
              @blur="toHalfWidth('payDayText')"
            />
            <span>日</span>
          </div>
          <span v-if="errors.payDay" class="field-error">{{ errors.payDay }}</span>
        </div>
      </section>

      <!-- 借入額と残高 -->
      <section class="tile wide" aria-labelledby="f-balance">
        <header class="tile-head">
          <span class="icon icon-green" aria-hidden="true"><AppIcon name="wallet" /></span>
          <h3 id="f-balance" class="tile-title">借入額と残高</h3>
        </header>
        <div class="two-columns">
          <div class="field">
            <label for="ln-principal">借入額（借りたときの金額）</label>
            <NInput
              v-model:value="form.principalText"
              size="large"
              class="number-input amount-input"
              :status="statusOf('principal')"
              :input-props="{ id: 'ln-principal', inputmode: 'numeric' }"
              @blur="toHalfWidth('principalText')"
            >
              <template #suffix>円</template>
            </NInput>
            <span v-if="errors.principal" class="field-error">{{ errors.principal }}</span>
          </div>
          <div class="field">
            <label for="ln-final">最終返済月（もともとの完済予定の月）</label>
            <NDatePicker
              :formatted-value="form.final_month || null"
              type="month"
              value-format="yyyy-MM"
              format="yyyy年M月"
              size="large"
              input-readonly
              placeholder="選ぶ"
              :status="statusOf('final')"
              :input-props="{ id: 'ln-final' }"
              @update:formatted-value="(v: string | null) => (form.final_month = v ?? '')"
            />
            <span v-if="errors.final" class="field-error">{{ errors.final }}</span>
          </div>
          <div class="field">
            <span class="field-label"
              ><label for="ln-base">計算の起点の月</label><HelpButton term="base_month"
            /></span>
            <NDatePicker
              :formatted-value="form.base_month || null"
              type="month"
              value-format="yyyy-MM"
              format="yyyy年M月"
              size="large"
              input-readonly
              placeholder="選ぶ"
              :status="statusOf('base')"
              :input-props="{ id: 'ln-base' }"
              @update:formatted-value="(v: string | null) => (form.base_month = v ?? '')"
            />
            <span v-if="errors.base" class="field-error">{{ errors.base }}</span>
          </div>
          <div class="field">
            <label for="ln-base-balance"
              >その月の返済が終わったあとの、毎月分の残高（ボーナス分を除く）</label
            >
            <NInput
              v-model:value="form.baseBalanceText"
              size="large"
              class="number-input amount-input"
              :status="statusOf('baseBalance')"
              :input-props="{ id: 'ln-base-balance', inputmode: 'numeric' }"
              @blur="toHalfWidth('baseBalanceText')"
            >
              <template #suffix>円</template>
            </NInput>
            <span class="sub-text"
              >銀行の返済予定表の「返済後残高」は、ボーナス分を含んだ合計のことが多いです。そのときは、ボーナス分の残高を引いた額を入れます。</span
            >
            <span v-if="errors.baseBalance" class="field-error">{{ errors.baseBalance }}</span>
          </div>
          <div v-if="isNew" class="field">
            <label for="ln-rate">その月の金利（年利）</label>
            <NInput
              v-model:value="form.firstRateText"
              size="large"
              class="number-input"
              placeholder="例：0.475"
              :status="statusOf('rate')"
              :input-props="{ id: 'ln-rate', inputmode: 'decimal' }"
              @blur="toHalfWidth('firstRateText')"
            >
              <template #suffix>％</template>
            </NInput>
            <span v-if="errors.rate" class="field-error">{{ errors.rate }}</span>
          </div>
        </div>
      </section>

      <!-- 返済方法と金利 -->
      <section class="tile" aria-labelledby="f-method">
        <header class="tile-head">
          <span class="icon icon-blue" aria-hidden="true"><AppIcon name="chart" /></span>
          <h3 id="f-method" class="tile-title">返済方法と金利</h3>
        </header>
        <!-- カーローンは元利均等だけなので、選ばせずに表示だけする -->
        <div v-if="isCar" class="field">
          <span class="field-label">返済方法</span>
          <span class="fixed-value"
            >元利均等<HelpButton term="equal_payment" /><span class="sub-text"
              >（毎月の返済額が同じ）</span
            ></span
          >
          <span v-if="errors.repayment_method" class="field-error">{{
            errors.repayment_method
          }}</span>
        </div>
        <div v-else class="field">
          <span class="field-label"
            >返済方法（元利均等<HelpButton term="equal_payment" />・元金均等<HelpButton
              term="equal_principal"
            />）</span
          >
          <NRadioGroup
            v-model:value="form.repayment_method"
            size="large"
            class="wide-radio"
            aria-label="返済方法"
          >
            <NRadioButton value="equal_payment">元利均等</NRadioButton>
            <NRadioButton value="equal_principal">元金均等</NRadioButton>
          </NRadioGroup>
          <span v-if="errors.repayment_method" class="field-error">{{
            errors.repayment_method
          }}</span>
        </div>
        <div class="field">
          <span class="field-label"
            >金利のタイプ（変動<HelpButton term="variable_rate" />・固定<HelpButton
              term="fixed_rate"
            />）</span
          >
          <NRadioGroup
            v-model:value="form.rate_type"
            size="large"
            class="wide-radio"
            aria-label="金利のタイプ"
          >
            <NRadioButton value="variable">変動</NRadioButton>
            <NRadioButton value="fixed">固定</NRadioButton>
          </NRadioGroup>
        </div>
        <template v-if="canUseFiveYearRule">
          <div class="switch-field">
            <NSwitch v-model:value="form.five_year_rule" aria-label="5年ルール・125%ルールあり" />
            <span class="switch-text"
              ><span aria-hidden="true" @click="form.five_year_rule = !form.five_year_rule"
                >5年ルール</span
              ><HelpButton term="five_year_rule" /><span
                aria-hidden="true"
                @click="form.five_year_rule = !form.five_year_rule"
                >・125%ルール</span
              ><HelpButton term="rule_125" /><span
                aria-hidden="true"
                @click="form.five_year_rule = !form.five_year_rule"
                >あり</span
              ></span
            >
          </div>
          <div v-if="form.five_year_rule" class="field">
            <label for="ln-review">次に返済額を見直す月（銀行の通知に書いてある月）</label>
            <NDatePicker
              :formatted-value="form.next_review_month || null"
              type="month"
              value-format="yyyy-MM"
              format="yyyy年M月"
              size="large"
              input-readonly
              placeholder="選ぶ"
              :status="statusOf('review')"
              :input-props="{ id: 'ln-review' }"
              @update:formatted-value="(v: string | null) => (form.next_review_month = v ?? '')"
            />
            <span v-if="errors.review" class="field-error">{{ errors.review }}</span>
          </div>
        </template>
      </section>

      <!-- ボーナス返済 -->
      <section class="tile" aria-labelledby="f-bonus">
        <header class="tile-head">
          <span class="icon icon-gold" aria-hidden="true"><AppIcon name="calendar" /></span>
          <h3 id="f-bonus" class="tile-title">ボーナス返済</h3>
          <HelpButton term="bonus_repayment" />
        </header>
        <div class="two-columns">
          <div class="field">
            <span class="field-label">1回目の月</span>
            <NSelect
              v-model:value="form.bonus_month_1"
              :options="bonus1Options"
              size="large"
              :status="statusOf('bonus')"
              aria-label="ボーナス返済月（1回目）"
            />
          </div>
          <div v-if="hasBonus" class="field">
            <span class="field-label">2回目の月</span>
            <NSelect
              v-model:value="form.bonus_month_2"
              :options="bonus2Options"
              size="large"
              :status="statusOf('bonus')"
              aria-label="ボーナス返済月（2回目）"
            />
          </div>
        </div>
        <div v-if="hasBonus" class="field">
          <label for="ln-bonus-balance">起点の月の、ボーナス分の残高</label>
          <NInput
            v-model:value="form.baseBonusText"
            size="large"
            class="number-input amount-input"
            :status="statusOf('bonus')"
            :input-props="{ id: 'ln-bonus-balance', inputmode: 'numeric' }"
            @blur="toHalfWidth('baseBonusText')"
          >
            <template #suffix>円</template>
          </NInput>
          <span v-if="baseTotal !== null" class="sub-text"
            >毎月分 {{ formatYen(parseInteger(form.baseBalanceText) ?? 0) }} ＋ ボーナス分
            {{ formatYen(parseInteger(form.baseBonusText) ?? 0) }} ＝ 合計
            <strong>{{
              formatYen(baseTotal)
            }}</strong>（銀行の表の「返済後残高」と同じか確かめてください）</span
          >
        </div>
        <span v-if="errors.bonus" class="field-error">{{ errors.bonus }}</span>
      </section>

      <!-- 返済中 -->
      <section class="tile wide">
        <div class="switch-field">
          <NSwitch v-model:value="form.is_active" aria-label="返済中" />
          <span aria-hidden="true" @click="form.is_active = !form.is_active">
            返済中（完済したらオフにする）
          </span>
        </div>
      </section>
    </div>

    <NAlert v-if="errors.form" type="error" role="alert" class="form-error">{{
      errors.form
    }}</NAlert>
    <div class="form-buttons">
      <NButton
        v-if="!isNew"
        type="error"
        secondary
        size="large"
        :disabled="sending"
        @click="remove"
      >
        削除
      </NButton>
      <span v-else />
      <span class="right-buttons">
        <NButton size="large" :disabled="sending" @click="cancelEdit">やめる</NButton>
        <NButton
          type="primary"
          size="large"
          attr-type="submit"
          class="save-button"
          :loading="sending"
          :disabled="sending"
        >
          保存
        </NButton>
      </span>
    </div>
  </form>
</template>

<style scoped>
/* ======== 詳細の表示 ======== */
.back-link {
  min-height: 44px;
  margin-bottom: 8px;
}

.loading {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 8px;
  padding: 32px;
  color: var(--color-sub);
}

.detail-view {
  font-variant-numeric: tabular-nums;
}

/* ---- 上：名前と編集ボタン（保険の詳細と同じ形） ---- */
.detail-head {
  display: flex;
  align-items: center;
  gap: 14px;
  margin-bottom: 16px;
}

.head-icon {
  display: inline-flex;
  flex: none;
  align-items: center;
  justify-content: center;
  width: 52px;
  height: 52px;
  border-radius: 14px;
  background: #fdf1e5;
  color: #d9822b;
}

.head-icon.ended {
  background: #f1f4f8;
  color: var(--color-sub);
}

.head-text {
  flex: 1;
  min-width: 0;
}

.head-title {
  margin: 0 0 4px;
  font-size: 20px;
  font-weight: 700;
}

.head-tags {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 6px 8px;
}

.head-sub {
  color: var(--color-sub);
  font-size: 13px;
}

.edit-button {
  flex: none;
}

/* ---- タブ（PillTabs と同じ見た目） ---- */
.tabs {
  display: flex;
  gap: 4px;
  margin: 0 0 16px;
  padding: 4px;
  border-radius: 12px;
  background: #e9edf3;
}

.tab {
  flex: 1;
  min-height: 44px;
  padding: 0 12px;
  border: none;
  border-radius: 9px;
  background: none;
  color: var(--color-sub);
  font-size: 15px;
  font-weight: 600;
  white-space: nowrap;
  transition:
    background 0.15s,
    color 0.15s;
}

.tab:hover {
  color: var(--color-text);
}

.tab.active {
  background: #fff;
  color: var(--color-primary);
  box-shadow:
    0 1px 2px rgba(16, 24, 40, 0.08),
    0 1px 6px rgba(16, 24, 40, 0.06);
}

@media (min-width: 768px) {
  .tabs {
    display: inline-flex;
  }

  .tab {
    flex: 0 0 auto;
    padding: 0 24px;
  }
}

/* ---- 概要：大事な3つ ---- */
.key-facts {
  display: grid;
  gap: 12px;
  margin-bottom: 16px;
}

@media (min-width: 900px) {
  .key-facts {
    grid-template-columns: 1.2fr 1fr 1fr;
  }
}

.fact {
  display: flex;
  flex-direction: column;
  gap: 6px;
  padding: 16px 20px;
  border: 1px solid #e6eaf0;
  border-radius: 14px;
  background: #fff;
  box-shadow:
    0 1px 2px rgba(16, 24, 40, 0.04),
    0 4px 12px rgba(16, 24, 40, 0.06);
}

/* 残高は青い帯にする */
.fact-hero {
  border: none;
  background: linear-gradient(135deg, #2f5d8a 0%, #1f3f63 100%);
  color: #fff;
}

.fact-label {
  display: flex;
  align-items: center;
  color: var(--color-sub);
  font-size: 13px;
  font-weight: 600;
}

.fact-hero .fact-label,
.fact-hero .fact-sub {
  color: rgba(255, 255, 255, 0.8);
}

.fact-number {
  font-size: 24px;
  font-weight: 700;
  line-height: 1.3;
}

.fact-hero .fact-number {
  font-size: 28px;
}

.fact-sub {
  display: inline-flex;
  flex-wrap: wrap;
  align-items: center;
  color: var(--color-sub);
  font-size: 13px;
}

.fact-none {
  color: var(--color-sub);
  font-size: 22px;
}

/* 元金（青）と利息（オレンジ）の横棒 */
.split-bar {
  display: block;
  height: 8px;
  border-radius: 4px;
  background: #f0b27a;
  overflow: hidden;
}

.split-principal {
  display: block;
  height: 100%;
  background: var(--color-primary);
}

.breakdown {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0 4px;
  color: var(--color-sub);
  font-size: 13px;
}

.legend {
  display: inline-block;
  width: 8px;
  height: 8px;
  margin-right: 2px;
  border-radius: 2px;
}

.legend-principal {
  background: var(--color-primary);
}

.legend-interest {
  margin-left: 8px;
  background: #f0b27a;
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
  margin-bottom: 12px;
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

.icon-green {
  background: #e7f5ec;
  color: #1e8e3e;
}

.icon-orange {
  background: #fdf1e5;
  color: #d9822b;
}

.note {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  margin: 0 0 12px;
}

.empty {
  padding: 12px 0;
}

/* 項目名と中身の並び（借入条件） */
.detail-list {
  margin: 0;
}

.detail-list > div {
  display: grid;
  grid-template-columns: 8em 1fr;
  gap: 12px;
  padding: 10px 0;
  border-bottom: 1px solid #eef1f5;
}

.detail-list > div:last-child {
  border-bottom: none;
}

.detail-list dt {
  display: flex;
  align-items: center;
  color: var(--color-sub);
  font-size: 14px;
}

.detail-list dd {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  margin: 0;
  min-width: 0;
}

/* 金利・上書き・繰上返済の行 */
.item-list {
  margin: 0 0 12px;
  padding: 0;
  list-style: none;
  border: 1px solid #e6eaf0;
  border-radius: 10px;
  overflow: hidden;
}

.item-list > li {
  border-bottom: 1px solid #eef1f5;
}

.item-list > li:last-child {
  border-bottom: none;
}

.item-row {
  display: flex;
  align-items: center;
  gap: 12px;
  width: 100%;
  min-height: 56px;
  padding: 8px 12px 8px 16px;
  border: none;
  border-radius: 0;
  background: none;
  color: inherit;
  text-align: left;
}

.item-row:hover {
  background: #f8fafc;
}

.item-row.current {
  background: var(--color-primary-light);
}

.item-main {
  display: flex;
  flex: 1;
  align-items: center;
  gap: 8px;
  min-width: 0;
}

.item-column {
  flex-direction: column;
  align-items: flex-start;
  gap: 0;
}

.item-value {
  font-size: 17px;
}

.chevron {
  color: #a8b3c0;
}

.add-row {
  align-self: flex-start;
}

/* 返済予定表 */
.table-wrap {
  overflow-x: auto;
  margin-bottom: 12px;
}

.schedule {
  white-space: nowrap;
}

.schedule th,
.schedule td {
  text-align: right;
}

.schedule th:first-child,
.schedule td:first-child {
  text-align: left;
}

.schedule tr.current td {
  background: var(--color-primary-light);
  font-weight: 700;
}

.schedule-buttons {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
  margin-bottom: 12px;
}

.sub-title {
  margin: 8px 0;
  font-size: 15px;
}

/* ======== 借入条件の登録・編集 ======== */
.edit-form {
  font-variant-numeric: tabular-nums;
}

.icon-gold {
  background: #fdf6e0;
  color: #b7870f;
}

/* PC では、カードを2列に並べる（借入額と残高・返済中は横いっぱい） */
.form-grid {
  display: grid;
  gap: 16px;
}

@media (min-width: 1024px) {
  .form-grid {
    grid-template-columns: 1fr 1fr;
    align-items: start;
  }

  .form-grid > .wide {
    grid-column: 1 / -1;
  }
}

.two-columns {
  display: grid;
  gap: 0 16px;
}

@media (min-width: 640px) {
  .two-columns {
    grid-template-columns: 1fr 1fr;
    align-items: end;
  }
}

.field-label {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
}

/* 選ばせずに決まっている値（カーローンの返済方法） */
.fixed-value {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  min-height: 40px;
  font-weight: 700;
}

.fixed-value .sub-text {
  font-weight: 400;
}

.tile .field:last-child {
  margin-bottom: 0;
}

/* 並んだボタンは、横いっぱいに広げる */
.wide-radio {
  display: flex;
}

.wide-radio :deep(.n-radio-button) {
  flex: 1;
  text-align: center;
}

.number-input :deep(input) {
  text-align: right;
}

.amount-input :deep(input) {
  font-weight: 700;
}

.inline {
  display: flex;
  align-items: center;
  gap: 8px;
}

.short {
  width: 96px;
}

/* スイッチ。NSwitch は label で包んでも文字のクリックが効かないので、文字を押しても切り替える */
.switch-field {
  display: flex;
  align-items: center;
  gap: 10px;
  min-height: 44px;
  margin-bottom: 8px;
  cursor: pointer;
}

.tile.wide .switch-field {
  margin-bottom: 0;
}

.switch-text {
  display: inline-flex;
  flex-wrap: wrap;
  align-items: center;
}

.form-error {
  margin-top: 16px;
}

.form-buttons {
  padding: 16px 20px;
  border: 1px solid #e6eaf0;
  border-radius: 14px;
  background: #fff;
}

.right-buttons {
  display: flex;
  gap: 12px;
}

.save-button {
  min-width: 120px;
}
</style>
