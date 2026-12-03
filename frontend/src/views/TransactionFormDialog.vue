<script setup lang="ts">
// SC-03 収支の入力・編集（一覧の上に重ねて表示）（F-04、F-06、F-33、D-4 4-3）
// 入力の確かめはサーバーが行い、間違いは項目の横に出す（D-4 1-5）
import { computed, onMounted, reactive, ref, watch } from 'vue'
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
import { parseInteger } from '@/utils/number'
import { vHalfWidthNumber } from '@/components/halfWidthNumber'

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
    <form novalidate @submit.prevent="save" @keydown.enter="preventImeEnter">
      <p v-if="isCsv" class="csv-note">CSV から取り込んだ収支は、費目とメモだけ直せます。</p>

      <div class="field">
        <span class="field-label">収入か支出か</span>
        <div class="kind-switch" role="radiogroup" aria-label="収入か支出か">
          <label :class="{ checked: form.kind === 'expense' }">
            <input v-model="form.kind" type="radio" value="expense" :disabled="isCsv" /> 支出
          </label>
          <label :class="{ checked: form.kind === 'income' }">
            <input v-model="form.kind" type="radio" value="income" :disabled="isCsv" /> 収入
          </label>
        </div>
        <span v-if="errors.kind" class="field-error">{{ errors.kind }}</span>
      </div>

      <div class="field">
        <label for="tx-date">日付</label>
        <input id="tx-date" v-model="form.date" type="date" :disabled="isCsv" />
        <span v-if="errors.date" class="field-error">{{ errors.date }}</span>
      </div>

      <div class="field">
        <label for="tx-amount">金額（円）</label>
        <input
          id="tx-amount"
          v-model="form.amountText"
          v-half-width-number
          type="text"
          inputmode="numeric"
          placeholder="例：5000"
          :disabled="isCsv"
        />
        <span v-if="errors.amount" class="field-error">{{ errors.amount }}</span>
      </div>

      <div class="field">
        <label for="tx-payment">支払い</label>
        <select id="tx-payment" v-model="form.payment" :disabled="isCsv">
          <option value="" disabled>口座・カードから選ぶ</option>
          <optgroup label="口座">
            <option v-for="a in accountOptions" :key="a.id" :value="`account:${a.id}`">
              {{ a.label }}
            </option>
          </optgroup>
          <optgroup label="カード">
            <option v-for="c in cardOptions" :key="c.id" :value="`card:${c.id}`">
              {{ c.label }}
            </option>
          </optgroup>
        </select>
        <span v-if="errors.payment" class="field-error">{{ errors.payment }}</span>
      </div>

      <div class="field">
        <label for="tx-payee">{{ form.kind === 'income' ? '入金元' : '支出先' }}</label>
        <input id="tx-payee" v-model="form.payee" type="text" :disabled="isCsv" />
        <span v-if="errors.payee" class="field-error">{{ errors.payee }}</span>
      </div>

      <div class="field">
        <span class="field-label">費目</span>
        <div v-for="(item, index) in form.items" :key="index" class="item-row">
          <select v-model.number="item.category_id" :aria-label="`費目${index + 1}`">
            <option :value="0" disabled>選ぶ</option>
            <option v-for="c in categoryOptions" :key="c.id" :value="c.id">{{ c.name }}</option>
          </select>
          <template v-if="index === 0">
            <span class="sub-text item-note">{{ firstItemNote }}</span>
          </template>
          <template v-else>
            <input
              v-model="item.amountText"
              v-half-width-number
              type="text"
              inputmode="numeric"
              class="item-amount"
              placeholder="空なら均等"
              :aria-label="`費目${index + 1}の金額`"
            />
            <button
              type="button"
              class="remove-item"
              :aria-label="`費目${index + 1}を外す`"
              @click="removeItem(index)"
            >
              ✕
            </button>
          </template>
        </div>
        <button type="button" class="add-item" @click="addItem">＋ 費目を追加</button>
        <span v-if="errors.items" class="field-error">{{ errors.items }}</span>
      </div>

      <div class="field">
        <label for="tx-memo">メモ</label>
        <input id="tx-memo" v-model="form.memo" type="text" />
        <span v-if="errors.memo" class="field-error">{{ errors.memo }}</span>
      </div>

      <p v-if="errors.form" class="field-error" role="alert">{{ errors.form }}</p>
      <div class="form-buttons">
        <button v-if="!isNew" type="button" class="danger" :disabled="sending" @click="remove">
          削除
        </button>
        <span v-else />
        <button type="submit" class="primary" :disabled="sending || loading">保存</button>
      </div>
    </form>
  </BaseDialog>
</template>

<style scoped>
.csv-note {
  margin: 0 0 16px;
  padding: 8px 12px;
  border-radius: var(--radius);
  background: var(--color-primary-light);
  font-size: 14px;
}

.kind-switch {
  display: flex;
  gap: 8px;
}

.kind-switch label {
  flex: 1;
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 4px;
  min-height: 44px;
  border: 1px solid var(--color-border);
  border-radius: var(--radius);
  cursor: pointer;
}

.kind-switch label.checked {
  border-color: var(--color-primary);
  background: var(--color-primary-light);
  color: var(--color-primary);
  font-weight: 700;
}

.kind-switch input {
  min-height: auto;
}

.item-row {
  display: flex;
  align-items: center;
  gap: 8px;
  margin-bottom: 8px;
}

.item-row select {
  flex: 1;
  min-width: 0;
}

.item-note {
  flex: 1;
}

.item-amount {
  width: 110px;
}

.remove-item {
  width: 44px;
  padding: 0;
}

.add-item {
  align-self: flex-start;
  border-style: dashed;
}
</style>
