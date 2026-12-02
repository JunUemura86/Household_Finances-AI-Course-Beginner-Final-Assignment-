<script setup lang="ts">
// SC-03 収支の入力・編集（一覧の上に重ねて表示）（F-04、F-06、F-33）
import { computed, reactive, ref, watch } from 'vue'
import BaseDialog from '@/components/BaseDialog.vue'
import { confirmDialog } from '@/components/useConfirm'
import { showToast } from '@/components/useToast'
import { mockDb, nextId } from '@/mock/data'
import { activeAccounts, activeCards } from '@/mock/api'
import type { Kind } from '@/types/codes'
import type { Transaction } from '@/types/models'
import { today } from '@/utils/date'
import { formatYen } from '@/utils/format'
import { preventImeEnter } from '@/utils/ime'
import { parseInteger } from '@/utils/number'
import { vHalfWidthNumber } from '@/components/halfWidthNumber'

const props = defineProps<{ transaction: Transaction | null }>()
const emit = defineEmits<{ close: [] }>()

const isNew = props.transaction === null
// CSV から取り込んだ収支は、費目とメモだけ直せる（D-6 3-6）
const isCsv = props.transaction?.source === 'csv'

interface ItemRow {
  category_id: number
  amountText: string
}

const t = props.transaction
const form = reactive({
  kind: (t?.kind ?? 'expense') as Kind,
  date: t?.date ?? today(),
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

// 使用中の費目だけを出す。ただし、この収支にすでに付いている費目は出す
const categoryOptions = computed(() =>
  mockDb.categories.filter(
    (c) => c.kind === form.kind && (c.is_active || form.items.some((i) => i.category_id === c.id)),
  ),
)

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

/** 最初の費目の横に出す説明（T-11 のルール） */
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

/** 入力の間違いを確かめる（D-4 4-3 の 422 と同じ決まり） */
function validate(): boolean {
  const e: Record<string, string> = {}
  if (!form.date) e.date = '日付を入力してください'
  if (amount.value === null) e.amount = '金額を数字で入力してください'
  if (!form.payment) e.payment = '支払いを1つ選んでください'
  if (form.items.some((i) => i.category_id === 0)) e.items = '費目を選んでください'
  const ids = form.items.map((i) => i.category_id).filter((id) => id !== 0)
  if (new Set(ids).size !== ids.length) e.items = '同じ費目が重なっています'
  const rest = form.items.slice(1)
  const filled = rest.filter((i) => i.amountText.trim() !== '')
  if (filled.length > 0 && filled.length !== rest.length) {
    e.items = '2つ目以降の費目は、金額をすべて入れるか、すべて空にしてください'
  } else if (filled.some((i) => toInt(i.amountText) === null)) {
    e.items = '費目の金額は数字で入力してください'
  } else if (filled.length > 0 && amount.value !== null) {
    const restSum = filled.reduce((s, i) => s + (toInt(i.amountText) ?? 0), 0)
    if (restSum > amount.value) e.items = '費目の金額の合計が、金額を超えています'
  }
  errors.value = e
  return Object.keys(e).length === 0
}

function save(): void {
  if (!validate()) return
  const [type, id] = form.payment.split(':')
  const data: Omit<Transaction, 'id'> = {
    date: form.date,
    kind: form.kind,
    amount: amount.value as number,
    payee: form.payee.trim(),
    account_id: type === 'account' ? Number(id) : null,
    card_id: type === 'card' ? Number(id) : null,
    memo: form.memo.trim(),
    source: props.transaction?.source ?? 'manual',
    items: form.items.map((item, index) => ({
      category_id: item.category_id,
      amount: index === 0 ? null : toInt(item.amountText),
    })),
  }
  const target = mockDb.transactions.find((x) => x.id === props.transaction?.id)
  if (target) {
    Object.assign(target, data)
  } else {
    mockDb.transactions.push({ id: nextId(mockDb.transactions), ...data })
  }
  showToast('保存しました')
  emit('close')
}

async function remove(): Promise<void> {
  if (!props.transaction) return
  const ok = await confirmDialog('この収支を消しますか？\n消すと元に戻せません。', {
    okLabel: '消す',
    danger: true,
  })
  if (!ok) return
  const index = mockDb.transactions.findIndex((x) => x.id === props.transaction?.id)
  if (index >= 0) mockDb.transactions.splice(index, 1)
  showToast('消しました')
  emit('close')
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
            <option v-for="a in activeAccounts()" :key="a.id" :value="`account:${a.id}`">
              {{ a.bank_name }} {{ a.label }}
            </option>
          </optgroup>
          <optgroup label="カード">
            <option v-for="c in activeCards()" :key="c.id" :value="`card:${c.id}`">
              {{ c.label }}
            </option>
          </optgroup>
        </select>
        <span v-if="errors.payment" class="field-error">{{ errors.payment }}</span>
      </div>

      <div class="field">
        <label for="tx-payee">{{ form.kind === 'income' ? '入金元' : '支出先' }}</label>
        <input id="tx-payee" v-model="form.payee" type="text" :disabled="isCsv" />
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
      </div>

      <div class="form-buttons">
        <button v-if="!isNew" type="button" class="danger" @click="remove">削除</button>
        <span v-else />
        <button type="submit" class="primary">保存</button>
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
