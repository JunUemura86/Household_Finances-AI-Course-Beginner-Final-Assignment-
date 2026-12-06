<script setup lang="ts">
// ローンの中にあるものの登録・修正・削除（SC-12 の上に重ねて表示）（D-4 3-8）
// 金利の変更（F-25）・返済額の上書き（F-27）・実際の繰上返済（F-34）
// 保存・削除すると、サーバーが計算し直した詳細（API-52 と同じ形）が返ってくるので、それを詳細の画面に渡す
import { reactive, ref } from 'vue'
import { NAlert, NButton, NDatePicker, NInput, NRadioButton, NRadioGroup } from 'naive-ui'
import BaseDialog from '@/components/BaseDialog.vue'
import HelpButton from '@/components/HelpButton.vue'
import { confirmDialog } from '@/components/useConfirm'
import { showToast } from '@/components/useToast'
import { asApiError } from '@/api/client'
import {
  createLoanItem,
  deleteLoanItem,
  updateLoanItem,
  type LoanDetail,
  type LoanItemKind,
} from '@/api/loans'
import type { PrepayTarget, PrepayType } from '@/types/codes'
import { monthOf, today } from '@/utils/date'
import { preventImeEnter } from '@/utils/ime'
import { parseInteger, toHalfWidthNumber } from '@/utils/number'

const props = defineProps<{
  loan: LoanDetail
  kind: 'rate' | 'override' | 'prepayment'
  /** 直すときの番号。null なら新しく登録する */
  itemId: number | null
}>()
const emit = defineEmits<{ close: []; saved: [loan: LoanDetail] }>()

const titles = {
  rate: '金利の変更',
  override: '返済額の上書き',
  prepayment: '繰上返済の記録',
} as const

/** API の住所で使う名前 */
const apiKind: Record<typeof props.kind, LoanItemKind> = {
  rate: 'rates',
  override: 'overrides',
  prepayment: 'prepayments',
}

const rate = props.loan.rates.find((r) => r.id === props.itemId)
const override = props.loan.overrides.find((o) => o.id === props.itemId)
const prepayment = props.loan.prepayments.find((p) => p.id === props.itemId)

// 金利の最初の1行（起点の月の金利）は消せない（D-4 3-8。サーバーも 422 で止める）
const isFirstRate =
  props.kind === 'rate' && rate !== undefined && props.loan.rates[0]?.id === rate.id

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

/** 空なら null、数として読めればその数、読めなければ入力した文字のまま（サーバーに間違いを返してもらう） */
const toNumber = (text: string): number | string | null =>
  parseInteger(text) ?? (text.trim() || null)

/** 金利は小数（例：0.475）。全角でも読めるようにしてから送る */
const toRate = (text: string): string | null => toHalfWidthNumber(text) || null

function toInput() {
  if (props.kind === 'rate') return { start_month: form.month, rate: toRate(form.rateText) }
  if (props.kind === 'override') {
    return {
      start_month: form.month,
      monthly_amount: toNumber(form.amountText),
      bonus_amount: toNumber(form.bonusText),
    }
  }
  return {
    paid_month: form.month,
    amount: toNumber(form.amountText),
    prepay_type: form.prepay_type,
    target: form.target,
    memo: form.memo.trim(),
  }
}

/** 数字の欄から離れたときに、全角の数字を半角に書き換える（入力中は日本語入力の変換を邪魔しないよう書き換えない） */
function toHalfWidth(key: 'rateText' | 'amountText' | 'bonusText'): void {
  form[key] = toHalfWidthNumber(form[key])
}

// 間違いがある欄は、枠を赤くする
const statusOf = (key: string) => (errors.value[key] ? 'error' : undefined)

// サーバーの項目名を、画面の欄に合わせる
const fieldOfScreen: Record<string, string> = {
  start_month: 'month',
  paid_month: 'month',
  monthly_amount: 'amount',
  bonus_amount: 'bonus',
}

// 保存・削除の途中は、ボタンを押せないようにする（二重に保存しないため）
const sending = ref(false)

async function send(action: () => Promise<LoanDetail>, doneMessage: string): Promise<void> {
  sending.value = true
  try {
    const loan = await action()
    showToast(doneMessage)
    emit('saved', loan)
  } catch (e) {
    const result: Record<string, string> = {}
    for (const item of asApiError(e).errors) {
      const key = item.field ? (fieldOfScreen[item.field] ?? item.field) : 'form'
      result[key] ??= item.message
    }
    errors.value = result
  } finally {
    sending.value = false
  }
}

function save(): void {
  const input = toInput()
  const kind = apiKind[props.kind]
  void send(
    () =>
      props.itemId === null
        ? createLoanItem(props.loan.id, kind, input)
        : updateLoanItem(kind, props.itemId, input),
    '保存しました。返済予定表を計算し直しました',
  )
}

async function remove(): Promise<void> {
  const id = props.itemId
  if (id === null) return
  const ok = await confirmDialog(`この${titles[props.kind]}を消しますか？`, {
    okLabel: '消す',
    danger: true,
  })
  if (ok) {
    await send(
      () => deleteLoanItem(apiKind[props.kind], id),
      '消しました。返済予定表を計算し直しました',
    )
  }
}
</script>

<template>
  <BaseDialog
    :title="`${titles[kind]}を${itemId === null ? '登録' : '直す'}`"
    @close="emit('close')"
  >
    <form novalidate class="item-form" @submit.prevent="save" @keydown.enter="preventImeEnter">
      <div class="field">
        <label for="item-month">
          {{ kind === 'prepayment' ? '繰上返済した月' : 'この月から' }}
        </label>
        <NDatePicker
          v-model:formatted-value="form.month"
          type="month"
          value-format="yyyy-MM"
          format="yyyy年M月"
          size="large"
          input-readonly
          :status="statusOf('month')"
          :input-props="{ id: 'item-month' }"
        />
        <span v-if="errors.month" class="field-error">{{ errors.month }}</span>
      </div>

      <template v-if="kind === 'rate'">
        <div class="field">
          <label for="item-rate">金利（年利）</label>
          <NInput
            v-model:value="form.rateText"
            size="large"
            class="number-input amount-input"
            placeholder="例：0.475"
            :status="statusOf('rate')"
            :input-props="{ id: 'item-rate', inputmode: 'decimal' }"
            @blur="toHalfWidth('rateText')"
          >
            <template #suffix>％</template>
          </NInput>
          <span class="sub-text">銀行から届く金利変更の通知に書いてある金利を入れます。</span>
          <span v-if="errors.rate" class="field-error">{{ errors.rate }}</span>
        </div>
      </template>

      <template v-else-if="kind === 'override'">
        <div class="field">
          <label for="item-amount">毎月の返済額</label>
          <NInput
            v-model:value="form.amountText"
            size="large"
            class="number-input amount-input"
            :status="statusOf('amount')"
            :input-props="{ id: 'item-amount', inputmode: 'numeric' }"
            @blur="toHalfWidth('amountText')"
          >
            <template #suffix>円</template>
          </NInput>
          <span class="sub-text">銀行から届く通知に書いてある返済額を入れます。</span>
          <span v-if="errors.amount" class="field-error">{{ errors.amount }}</span>
        </div>
        <div class="field">
          <label for="item-bonus">ボーナス月の加算額（なければ空）</label>
          <NInput
            v-model:value="form.bonusText"
            size="large"
            class="number-input"
            :status="statusOf('bonus')"
            :input-props="{ id: 'item-bonus', inputmode: 'numeric' }"
            @blur="toHalfWidth('bonusText')"
          >
            <template #suffix>円</template>
          </NInput>
          <span v-if="errors.bonus" class="field-error">{{ errors.bonus }}</span>
        </div>
      </template>

      <template v-else>
        <div class="field">
          <label for="item-amount">金額</label>
          <NInput
            v-model:value="form.amountText"
            size="large"
            class="number-input amount-input"
            :status="statusOf('amount')"
            :input-props="{ id: 'item-amount', inputmode: 'numeric' }"
            @blur="toHalfWidth('amountText')"
          >
            <template #suffix>円</template>
          </NInput>
          <span v-if="errors.amount" class="field-error">{{ errors.amount }}</span>
        </div>
        <div class="field">
          <!-- ⓘ はボタンの中に入れると押し間違えるので、見出しの横に置く -->
          <span class="field-label"
            >型（期間短縮型<HelpButton term="shorten" />・返済額軽減型<HelpButton
              term="reduce"
            />）</span
          >
          <NRadioGroup
            v-model:value="form.prepay_type"
            size="large"
            class="wide-radio"
            aria-label="型"
          >
            <NRadioButton value="shorten">期間短縮型</NRadioButton>
            <NRadioButton value="reduce">返済額軽減型</NRadioButton>
          </NRadioGroup>
        </div>
        <div class="field">
          <span class="field-label">対象</span>
          <NRadioGroup
            v-model:value="form.target"
            size="large"
            class="wide-radio"
            aria-label="対象"
          >
            <NRadioButton value="monthly">毎月分</NRadioButton>
            <NRadioButton value="bonus">ボーナス分</NRadioButton>
          </NRadioGroup>
        </div>
        <div class="field">
          <label for="item-memo">メモ</label>
          <NInput v-model:value="form.memo" size="large" :input-props="{ id: 'item-memo' }" />
        </div>
      </template>

      <NAlert v-if="isFirstRate" type="info" :show-icon="false" class="note">
        計算の起点の月の金利なので、消すことはできません（直すことはできます）。
      </NAlert>

      <NAlert v-if="errors.form" type="error" role="alert" class="note">{{ errors.form }}</NAlert>
      <NAlert v-if="errors.prepay_type || errors.target" type="error" role="alert" class="note">
        {{ errors.prepay_type || errors.target }}
      </NAlert>
      <div class="form-buttons">
        <NButton
          v-if="itemId !== null && !isFirstRate"
          type="error"
          secondary
          size="large"
          :disabled="sending"
          @click="remove"
        >
          削除
        </NButton>
        <span v-else />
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
      </div>
    </form>
  </BaseDialog>
</template>

<style scoped>
.item-form {
  font-variant-numeric: tabular-nums;
}

.field-label {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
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

.note {
  margin-top: 8px;
}

.save-button {
  min-width: 120px;
}
</style>
