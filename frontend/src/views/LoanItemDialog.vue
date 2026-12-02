<script setup lang="ts">
// ローンの中にあるものの登録・修正・削除（SC-12 の上に重ねて表示）
// 金利の変更（F-25）・返済額の上書き（F-27）・実際の繰上返済（F-34）
import { computed, reactive, ref } from 'vue'
import BaseDialog from '@/components/BaseDialog.vue'
import HelpButton from '@/components/HelpButton.vue'
import { vHalfWidthNumber } from '@/components/halfWidthNumber'
import { confirmDialog } from '@/components/useConfirm'
import { showToast } from '@/components/useToast'
import { mockDb, nextId } from '@/mock/data'
import type { PrepayTarget, PrepayType } from '@/types/codes'
import type { Loan, LoanOverride, LoanPrepayment, LoanRate } from '@/types/models'
import { monthOf, today } from '@/utils/date'
import { preventImeEnter } from '@/utils/ime'
import { parseInteger, toHalfWidthNumber } from '@/utils/number'

const props = defineProps<{
  loan: Loan
  kind: 'rate' | 'override' | 'prepayment'
  /** 直すときの番号。null なら新しく登録する */
  itemId: number | null
}>()
const emit = defineEmits<{ close: [] }>()

const titles = {
  rate: '金利の変更',
  override: '返済額の上書き',
  prepayment: '繰上返済の記録',
} as const

// 作り物のデータの中の、このローンを探す（画面から受け取ったものは直接書き換えない）
const target = computed(() => mockDb.loans.find((l) => l.id === props.loan.id) as Loan)
const rate = props.loan.rates.find((r) => r.id === props.itemId)
const override = props.loan.overrides.find((o) => o.id === props.itemId)
const prepayment = props.loan.prepayments.find((p) => p.id === props.itemId)

// 金利の最初の1行（起点の月の金利）は消せない（D-4 3-8）
const isFirstRate =
  props.kind === 'rate' &&
  rate !== undefined &&
  [...props.loan.rates].sort((a, b) => a.start_month.localeCompare(b.start_month))[0]?.id ===
    rate.id

const form = reactive({
  month: rate?.start_month ?? override?.start_month ?? prepayment?.paid_month ?? monthOf(today()),
  rateText: rate ? String(rate.rate) : '',
  amountText: override
    ? String(override.monthly_amount)
    : prepayment
      ? String(prepayment.amount)
      : '',
  bonusText: override?.bonus_amount != null ? String(override.bonus_amount) : '',
  prepay_type: (prepayment?.prepay_type ?? 'shorten') as PrepayType,
  target: (prepayment?.target ?? 'monthly') as PrepayTarget,
  memo: prepayment?.memo ?? '',
})
const errors = ref<Record<string, string>>({})

function validate(): boolean {
  const e: Record<string, string> = {}
  if (!form.month) e.month = '月を入力してください'
  if (props.kind === 'rate') {
    const value = Number(toHalfWidthNumber(form.rateText))
    if (!form.rateText.trim() || Number.isNaN(value) || value < 0 || value > 20)
      e.rate = '金利を 0〜20 の数字で入力してください（例：0.475）'
  } else {
    if ((parseInteger(form.amountText) ?? 0) <= 0) e.amount = '金額を数字で入力してください'
    if (
      props.kind === 'override' &&
      toHalfWidthNumber(form.bonusText) !== '' &&
      parseInteger(form.bonusText) === null
    )
      e.bonus = 'ボーナス月の加算額は数字で入力してください'
  }
  errors.value = e
  return Object.keys(e).length === 0
}

function save(): void {
  if (!validate()) return
  const loan = target.value
  if (props.kind === 'rate') {
    const data: Omit<LoanRate, 'id'> = {
      start_month: form.month,
      rate: Number(toHalfWidthNumber(form.rateText)),
    }
    const found = loan.rates.find((r) => r.id === props.itemId)
    if (found) Object.assign(found, data)
    else loan.rates.push({ id: nextId(mockDb.loans.flatMap((l) => l.rates)), ...data })
  } else if (props.kind === 'override') {
    const data: Omit<LoanOverride, 'id'> = {
      start_month: form.month,
      monthly_amount: parseInteger(form.amountText) ?? 0,
      bonus_amount: parseInteger(form.bonusText),
    }
    const found = loan.overrides.find((o) => o.id === props.itemId)
    if (found) Object.assign(found, data)
    else loan.overrides.push({ id: nextId(mockDb.loans.flatMap((l) => l.overrides)), ...data })
  } else {
    const data: Omit<LoanPrepayment, 'id'> = {
      paid_month: form.month,
      amount: parseInteger(form.amountText) ?? 0,
      prepay_type: form.prepay_type,
      target: form.target,
      memo: form.memo.trim(),
    }
    const found = loan.prepayments.find((p) => p.id === props.itemId)
    if (found) Object.assign(found, data)
    else loan.prepayments.push({ id: nextId(mockDb.loans.flatMap((l) => l.prepayments)), ...data })
  }
  showToast('保存しました。返済予定表を計算し直しました')
  emit('close')
}

async function remove(): Promise<void> {
  const ok = await confirmDialog(`この${titles[props.kind]}を消しますか？`, {
    okLabel: '消す',
    danger: true,
  })
  if (!ok) return
  const loan = target.value
  const list =
    props.kind === 'rate'
      ? loan.rates
      : props.kind === 'override'
        ? loan.overrides
        : loan.prepayments
  const index = list.findIndex((x) => x.id === props.itemId)
  if (index >= 0) list.splice(index, 1)
  showToast('消しました。返済予定表を計算し直しました')
  emit('close')
}
</script>

<template>
  <BaseDialog
    :title="`${titles[kind]}を${itemId === null ? '登録' : '直す'}`"
    @close="emit('close')"
  >
    <form novalidate @submit.prevent="save" @keydown.enter="preventImeEnter">
      <div class="field">
        <label for="item-month">
          {{ kind === 'prepayment' ? '繰上返済した月' : 'この月から' }}
        </label>
        <input id="item-month" v-model="form.month" type="month" />
        <span v-if="errors.month" class="field-error">{{ errors.month }}</span>
      </div>

      <template v-if="kind === 'rate'">
        <div class="field">
          <label for="item-rate">金利（年利 ％）</label>
          <input
            id="item-rate"
            v-model="form.rateText"
            v-half-width-number
            type="text"
            inputmode="decimal"
            placeholder="例：0.475"
          />
          <span class="sub-text">銀行から届く金利変更の通知に書いてある金利を入れます。</span>
          <span v-if="errors.rate" class="field-error">{{ errors.rate }}</span>
        </div>
      </template>

      <template v-else-if="kind === 'override'">
        <div class="field">
          <label for="item-amount">毎月の返済額（円）</label>
          <input
            id="item-amount"
            v-model="form.amountText"
            v-half-width-number
            type="text"
            inputmode="numeric"
          />
          <span class="sub-text">銀行から届く通知に書いてある返済額を入れます。</span>
          <span v-if="errors.amount" class="field-error">{{ errors.amount }}</span>
        </div>
        <div class="field">
          <label for="item-bonus">ボーナス月の加算額（円・なければ空）</label>
          <input
            id="item-bonus"
            v-model="form.bonusText"
            v-half-width-number
            type="text"
            inputmode="numeric"
          />
          <span v-if="errors.bonus" class="field-error">{{ errors.bonus }}</span>
        </div>
      </template>

      <template v-else>
        <div class="field">
          <label for="item-amount">金額（円）</label>
          <input
            id="item-amount"
            v-model="form.amountText"
            v-half-width-number
            type="text"
            inputmode="numeric"
          />
          <span v-if="errors.amount" class="field-error">{{ errors.amount }}</span>
        </div>
        <div class="field">
          <span class="field-label">型</span>
          <label class="radio">
            <input v-model="form.prepay_type" type="radio" value="shorten" />
            期間短縮型<HelpButton term="shorten" />
          </label>
          <label class="radio">
            <input v-model="form.prepay_type" type="radio" value="reduce" />
            返済額軽減型<HelpButton term="reduce" />
          </label>
        </div>
        <div class="field">
          <label for="item-target">対象</label>
          <select id="item-target" v-model="form.target">
            <option value="monthly">毎月分</option>
            <option value="bonus">ボーナス分</option>
          </select>
        </div>
        <div class="field">
          <label for="item-memo">メモ</label>
          <input id="item-memo" v-model="form.memo" type="text" />
        </div>
      </template>

      <p v-if="isFirstRate" class="sub-text">
        計算の起点の月の金利なので、消すことはできません（直すことはできます）。
      </p>

      <div class="form-buttons">
        <button v-if="itemId !== null && !isFirstRate" type="button" class="danger" @click="remove">
          削除
        </button>
        <span v-else />
        <button type="submit" class="primary">保存</button>
      </div>
    </form>
  </BaseDialog>
</template>

<style scoped>
.radio {
  display: flex;
  align-items: center;
  gap: 8px;
  min-height: 44px;
}

.radio input {
  width: 20px;
  height: 20px;
  min-height: auto;
}
</style>
