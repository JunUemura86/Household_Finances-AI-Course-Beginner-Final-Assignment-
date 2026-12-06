<script setup lang="ts">
// SC-03 収支の入力・編集（一覧の上に重ねて表示）（F-04、F-06、F-33、D-4 4-3）
// 入力の確かめはサーバーが行い、間違いは項目の横に出す（D-4 1-5）
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { NAlert, NButton, NDatePicker, NInput, NRadioButton, NRadioGroup, NSelect } from 'naive-ui'
import AppIcon from '@/components/AppIcon.vue'
import BaseDialog from '@/components/BaseDialog.vue'
import { confirmDialog } from '@/components/useConfirm'
import { showToast } from '@/components/useToast'
import { asApiError } from '@/api/client'
import { fetchAccounts, fetchCards, fetchCategories } from '@/api/settings'
import {
  createTransaction,
  deleteTransaction,
  updateTransaction,
  type TransactionInput,
  type TransactionRecord,
} from '@/api/transactions'
import type { Kind } from '@/types/codes'
import type { Account, Card, Category } from '@/types/models'
import { filters } from '@/components/useFilters'
import { dateIn, monthOf, today } from '@/utils/date'
import { formatYen } from '@/utils/format'
import { preventImeEnter } from '@/utils/ime'
import { parseInteger, toHalfWidthNumber } from '@/utils/number'

const props = defineProps<{ transaction: TransactionRecord | null }>()
/** saved：保存・削除したとき。保存したときは、その収支の日付を渡す（一覧の月を合わせるため） */
const emit = defineEmits<{ close: []; saved: [date: string | null] }>()

const isNew = props.transaction === null
// CSV から取り込んだ収支は、費目とメモだけ直せる（D-6 3-6）
const isCsv = props.transaction?.source === 'csv'

interface ItemRow {
  category_id: number
  amountText: string
}

const t = props.transaction

/**
 * 新しく追加するときの日付の最初の値。今月を見ていれば今日、ほかの月を見ていればその月の1日
 * （見ている月の収支を入れることが多く、保存したあとに一覧に見えるように）
 */
function defaultDate(): string {
  return filters.month === monthOf(today()) ? today() : dateIn(filters.month, 1)
}

const form = reactive({
  kind: (t?.kind ?? 'expense') as Kind,
  date: t?.date ?? defaultDate(),
  amountText: t ? String(t.amount) : '',
  payment: t ? (t.card_id ? `card:${t.card_id}` : `account:${t.account_id}`) : '',
  payee: t?.payee ?? '',
  memo: t?.memo ?? '',
  items: (t?.items.map((i) => ({
    category_id: i.category_id,
    amountText: i.amount === null ? '' : String(i.amount),
  })) ?? [{ category_id: 0, amountText: '' }]) as ItemRow[],
})
const errors = ref<Record<string, string>>({})

// ---- 選択肢の読み込み（段階4の設定の API） ----
const categories = ref<Category[]>([])
const accounts = ref<Account[]>([])
const cards = ref<Card[]>([])
const loading = ref(true)

onMounted(async () => {
  try {
    ;[categories.value, accounts.value, cards.value] = await Promise.all([
      fetchCategories(),
      fetchAccounts(),
      fetchCards(),
    ])
  } catch (e) {
    errors.value = { form: asApiError(e).message }
  } finally {
    loading.value = false
  }
})

// 使用中の費目を出す。この収支にすでに付いている費目は、消した（非表示の）ものでも出す
const categoryOptions = computed(() => {
  const options: { id: number; name: string; kind: Kind }[] = categories.value.filter(
    (c) => c.kind === form.kind,
  )
  for (const item of t?.items ?? []) {
    if (t?.kind === form.kind && !options.some((c) => c.id === item.category_id)) {
      options.push({ id: item.category_id, name: item.category_name, kind: form.kind })
    }
  }
  return options
})

// 支払いの選択肢。この収支の口座・カードを消していても、そのまま選べるように出す
const accountOptions = computed(() => {
  const options = accounts.value.map((a) => ({ id: a.id, label: `${a.bank_name} ${a.label}` }))
  if (t?.account_id && !options.some((a) => a.id === t.account_id)) {
    options.push({ id: t.account_id, label: t.payment_label })
  }
  return options
})

const cardOptions = computed(() => {
  const options = cards.value.map((c) => ({ id: c.id, label: c.label }))
  if (t?.card_id && !options.some((c) => c.id === t.card_id)) {
    options.push({ id: t.card_id, label: t.payment_label })
  }
  return options
})

// 選択欄（NSelect）の選択肢。支払いは「口座」「カード」のまとまりに分けて出す
// なお、選択欄は、まだ選んでいないとき null にしないと「選ぶ」の案内が出ない（画面のデータでは 0 や '' で表している）
// そのため画面では `|| null` を付けて渡し、選んだら元の形に戻す
const paymentSelectOptions = computed(() => [
  {
    type: 'group',
    label: '口座',
    key: 'account',
    children: accountOptions.value.map((a) => ({ label: a.label, value: `account:${a.id}` })),
  },
  {
    type: 'group',
    label: 'カード',
    key: 'card',
    children: cardOptions.value.map((c) => ({ label: c.label, value: `card:${c.id}` })),
  },
])
const categorySelectOptions = computed(() =>
  categoryOptions.value.map((c) => ({ label: c.name, value: c.id })),
)

/**
 * 金額の欄から離れたときに、全角の数字を半角に書き換える
 * （入力中に書き換えると日本語入力の変換を邪魔するので、離れたときにする）
 */
function toHalfWidth(target: { amountText: string }): void {
  target.amountText = toHalfWidthNumber(target.amountText)
}

// 間違いがある欄は、枠を赤くする
const statusOf = (key: string) => (errors.value[key] ? 'error' : undefined)

// 収入・支出を切り替えたら、合わない費目は選び直してもらう
watch(
  () => form.kind,
  () => {
    for (const item of form.items) {
      if (!categoryOptions.value.some((c) => c.id === item.category_id)) item.category_id = 0
    }
  },
)

/** 整数にする。全角の数字やカンマでも読める。数でなければ null */
const toInt = parseInteger

const amount = computed(() => toInt(form.amountText))
const restFixed = computed(() => form.items.slice(1).some((i) => i.amountText.trim() !== ''))

/**
 * 最初の費目の横に出す説明（T-11 のルール）。入力しながら変わる目安なので画面で計算する。
 * 保存したあとに一覧に出る金額は、サーバーが計算したもの
 */
const firstItemNote = computed(() => {
  if (form.items.length < 2 || amount.value === null) return ''
  if (!restFixed.value) {
    const each = Math.trunc(amount.value / form.items.length)
    return `均等に分けます（1つあたり約 ${formatYen(each)}）`
  }
  const restSum = form.items.slice(1).reduce((s, i) => s + (toInt(i.amountText) ?? 0), 0)
  return `残り ${formatYen(amount.value - restSum)}`
})

function addItem(): void {
  form.items.push({ category_id: 0, amountText: '' })
}

function removeItem(index: number): void {
  form.items.splice(index, 1)
}

/**
 * 入力された金額を送る形にする。数として読めればその数、空なら null、
 * 読めなければ文字のまま送り、サーバーに「数字で入力してください」と返してもらう
 */
function amountValue(text: string): number | string | null {
  return toInt(text) ?? (text.trim() || null)
}

function toInput(): TransactionInput {
  const [type, id] = form.payment.split(':')
  return {
    date: form.date,
    kind: form.kind,
    amount: amountValue(form.amountText),
    payee: form.payee.trim(),
    account_id: type === 'account' ? Number(id) : null,
    card_id: type === 'card' ? Number(id) : null,
    memo: form.memo.trim(),
    // 費目を選んでいない行も送り、サーバーに「費目を選んでください」と返してもらう
    items: form.items.map((item, index) => ({
      category_id: item.category_id,
      amount: index === 0 ? null : amountValue(item.amountText),
    })),
  }
}

// サーバーの項目名を、画面の欄に合わせる（口座・カードは「支払い」の欄にまとめて出す）
const fieldOfScreen: Record<string, string> = { account_id: 'payment', card_id: 'payment' }

// 保存・削除の途中は、ボタンを押せないようにする（二重に保存しないため）
const sending = ref(false)

async function send(
  action: () => Promise<{ date: string } | void>,
  doneMessage: string,
): Promise<void> {
  sending.value = true
  try {
    const saved = await action()
    showToast(doneMessage)
    emit('saved', saved ? saved.date : null)
  } catch (e) {
    const error = asApiError(e)
    const result: Record<string, string> = {}
    for (const item of error.errors) {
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
  void send(() => (t ? updateTransaction(t.id, input) : createTransaction(input)), '保存しました')
}

async function remove(): Promise<void> {
  if (!t) return
  const ok = await confirmDialog('この収支を消しますか？\n消すと元に戻せません。', {
    okLabel: '消す',
    danger: true,
  })
  if (ok) await send(() => deleteTransaction(t.id), '消しました')
}
</script>

<template>
  <BaseDialog :title="isNew ? '収支を追加' : '収支を編集'" @close="emit('close')">
    <form novalidate class="tx-form" @submit.prevent="save" @keydown.enter="preventImeEnter">
      <NAlert v-if="isCsv" type="info" :show-icon="false" class="csv-note">
        CSV から取り込んだ収支は、費目とメモだけ直せます。
      </NAlert>

      <div class="field">
        <span class="field-label">収入か支出か</span>
        <NRadioGroup
          v-model:value="form.kind"
          size="large"
          class="kind-switch"
          :class="`kind-${form.kind}`"
          :disabled="isCsv"
          aria-label="収入か支出か"
        >
          <NRadioButton value="expense">支出</NRadioButton>
          <NRadioButton value="income">収入</NRadioButton>
        </NRadioGroup>
        <span v-if="errors.kind" class="field-error">{{ errors.kind }}</span>
      </div>

      <div class="two-columns">
        <div class="field">
          <label for="tx-date">日付</label>
          <NDatePicker
            v-model:formatted-value="form.date"
            type="date"
            value-format="yyyy-MM-dd"
            format="yyyy/MM/dd"
            size="large"
            input-readonly
            :disabled="isCsv"
            :status="statusOf('date')"
            :input-props="{ id: 'tx-date' }"
          />
          <span v-if="errors.date" class="field-error">{{ errors.date }}</span>
        </div>

        <div class="field">
          <label for="tx-amount">金額</label>
          <NInput
            v-model:value="form.amountText"
            size="large"
            placeholder="例：5000"
            :disabled="isCsv"
            :status="statusOf('amount')"
            :input-props="{ id: 'tx-amount', inputmode: 'numeric' }"
            class="amount-input"
            @blur="toHalfWidth(form)"
          >
            <template #suffix>円</template>
          </NInput>
          <span v-if="errors.amount" class="field-error">{{ errors.amount }}</span>
        </div>
      </div>

      <div class="field">
        <span id="tx-payment-label" class="field-label">支払い</span>
        <NSelect
          :value="form.payment || null"
          :options="paymentSelectOptions"
          size="large"
          placeholder="口座・カードから選ぶ"
          :disabled="isCsv"
          :status="statusOf('payment')"
          aria-labelledby="tx-payment-label"
          @update:value="(v: string | null) => (form.payment = v ?? '')"
        />
        <span v-if="errors.payment" class="field-error">{{ errors.payment }}</span>
      </div>

      <div class="field">
        <label for="tx-payee">{{ form.kind === 'income' ? '入金元' : '支出先' }}</label>
        <NInput
          v-model:value="form.payee"
          size="large"
          :disabled="isCsv"
          :status="statusOf('payee')"
          :input-props="{ id: 'tx-payee' }"
        />
        <span v-if="errors.payee" class="field-error">{{ errors.payee }}</span>
      </div>

      <div class="field">
        <span class="field-label">費目</span>
        <div class="items">
          <div v-for="(item, index) in form.items" :key="index" class="item-row">
            <NSelect
              :value="item.category_id || null"
              :options="categorySelectOptions"
              size="large"
              placeholder="選ぶ"
              class="item-category"
              :status="statusOf('items')"
              :aria-label="`費目${index + 1}`"
              @update:value="(v: number | null) => (item.category_id = v ?? 0)"
            />
            <template v-if="index === 0">
              <span v-if="firstItemNote" class="item-note">{{ firstItemNote }}</span>
            </template>
            <template v-else>
              <NInput
                v-model:value="item.amountText"
                size="large"
                placeholder="空なら均等"
                class="item-amount"
                :input-props="{ inputmode: 'numeric', 'aria-label': `費目${index + 1}の金額` }"
                @blur="toHalfWidth(item)"
              >
                <template #suffix>円</template>
              </NInput>
              <NButton
                quaternary
                circle
                size="large"
                :aria-label="`費目${index + 1}を外す`"
                @click="removeItem(index)"
              >
                <template #icon><AppIcon name="close" /></template>
              </NButton>
            </template>
          </div>
        </div>
        <NButton dashed size="large" class="add-item" @click="addItem">
          <template #icon><AppIcon name="plus" /></template>
          費目を追加
        </NButton>
        <span v-if="errors.items" class="field-error">{{ errors.items }}</span>
      </div>

      <div class="field">
        <label for="tx-memo">メモ</label>
        <NInput
          v-model:value="form.memo"
          size="large"
          :status="statusOf('memo')"
          :input-props="{ id: 'tx-memo' }"
        />
        <span v-if="errors.memo" class="field-error">{{ errors.memo }}</span>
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
        <NButton
          type="primary"
          size="large"
          attr-type="submit"
          class="save-button"
          :loading="sending"
          :disabled="sending || loading"
        >
          保存
        </NButton>
      </div>
    </form>
  </BaseDialog>
</template>

<style scoped>
.tx-form {
  font-variant-numeric: tabular-nums;
}

.csv-note {
  margin-bottom: 16px;
}

/* 収入・支出の切り替え：横いっぱいに2つ並べ、支出は赤・収入は緑で目立たせる */
.kind-switch {
  display: flex;
}

.kind-switch :deep(.n-radio-button) {
  flex: 1;
  text-align: center;
}

.kind-expense :deep(.n-radio-button--checked) {
  --n-button-color-active: #fdecec !important;
  --n-button-text-color-active: #c62828 !important;
  --n-button-border-color-active: #c62828 !important;
  font-weight: 700;
}

.kind-income :deep(.n-radio-button--checked) {
  --n-button-color-active: #e7f5ec !important;
  --n-button-text-color-active: #1e8e3e !important;
  --n-button-border-color-active: #1e8e3e !important;
  font-weight: 700;
}

/* 日付と金額：PC では横に2つ並べる */
.two-columns {
  display: grid;
  gap: 0 12px;
}

@media (min-width: 560px) {
  .two-columns {
    grid-template-columns: 1fr 1fr;
  }
}

.amount-input :deep(input) {
  font-weight: 700;
  text-align: right;
}

/* 費目：選択欄・金額・外すボタンを1行に並べる */
.items {
  display: flex;
  flex-direction: column;
  gap: 8px;
  margin-bottom: 8px;
}

.item-row {
  display: flex;
  align-items: center;
  gap: 8px;
}

.item-category {
  flex: 1;
  min-width: 0;
}

.item-note {
  flex: 1;
  color: var(--color-sub);
  font-size: 13px;
}

.item-amount {
  flex: none;
  width: 130px;
}

.item-amount :deep(input) {
  text-align: right;
}

.add-item {
  align-self: flex-start;
}

.form-error {
  margin-top: 8px;
}

.save-button {
  min-width: 120px;
}
</style>
