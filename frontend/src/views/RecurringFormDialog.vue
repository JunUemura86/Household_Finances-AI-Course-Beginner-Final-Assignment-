<script setup lang="ts">
// 固定費の追加・編集（SC-07 の上に重ねて表示）（F-07、D-4 2-5）
// 入力の確かめはサーバーが行い、間違いは項目の横に出す（D-4 1-5）
import { computed, onMounted, reactive, ref } from 'vue'
import BaseDialog from '@/components/BaseDialog.vue'
import { confirmDialog } from '@/components/useConfirm'
import { showToast } from '@/components/useToast'
import { asApiError } from '@/api/client'
import {
  createRecurring,
  deleteRecurring,
  updateRecurring,
  type RecurringInput,
  type RecurringRecord,
} from '@/api/recurrings'
import { fetchAccounts, fetchCategories } from '@/api/settings'
import type { Account, Category } from '@/types/models'
import { monthOf, today } from '@/utils/date'
import { preventImeEnter } from '@/utils/ime'
import { parseInteger } from '@/utils/number'
import { vHalfWidthNumber } from '@/components/halfWidthNumber'

const props = defineProps<{ recurring: RecurringRecord | null }>()
const emit = defineEmits<{ close: []; saved: [] }>()

const r = props.recurring
const cycleChoice = (months: number) => (months === 1 || months === 12 ? String(months) : 'n')

const form = reactive({
  name: r?.name ?? '',
  amountText: r?.amount != null ? String(r.amount) : '',
  category_id: r?.category_id ?? 0,
  account_id: r?.account_id ?? 0,
  cycle: cycleChoice(r?.cycle_months ?? 1),
  cycleMonthsText: r && cycleChoice(r.cycle_months) === 'n' ? String(r.cycle_months) : '3',
  payDayText: r ? String(r.pay_day) : '',
  start_month: r?.start_month ?? monthOf(today()),
  end_month: r?.end_month ?? '',
})
const errors = ref<Record<string, string>>({})

// ---- 選択肢の読み込み（段階4の設定の API） ----
const categories = ref<Category[]>([])
const accounts = ref<Account[]>([])
const loading = ref(true)

onMounted(async () => {
  try {
    const [categoryList, accountList] = await Promise.all([fetchCategories(), fetchAccounts()])
    categories.value = categoryList.filter((c) => c.kind === 'expense')
    accounts.value = accountList
  } catch (e) {
    errors.value = { form: asApiError(e).message }
  } finally {
    loading.value = false
  }
})

// 使用中のものを出す。この固定費にすでに付いている消した費目・口座も、そのまま選べるように出す
const categoryOptions = computed(() => {
  const options = categories.value.map((c) => ({ id: c.id, name: c.name }))
  if (r && !options.some((c) => c.id === r.category_id)) {
    options.push({ id: r.category_id, name: r.category_name })
  }
  return options
})

const accountOptions = computed(() => {
  const options = accounts.value.map((a) => ({ id: a.id, label: `${a.bank_name} ${a.label}` }))
  if (r && !options.some((a) => a.id === r.account_id)) {
    options.push({ id: r.account_id, label: r.account_label })
  }
  return options
})

/** 空なら null、数として読めればその数、読めなければ入力した文字のまま（サーバーに間違いを返してもらう） */
const toNumber = (text: string): number | string | null =>
  parseInteger(text) ?? (text.trim() || null)

function toInput(): RecurringInput {
  return {
    name: form.name.trim(),
    amount: toNumber(form.amountText),
    category_id: form.category_id,
    account_id: form.account_id,
    cycle_months: form.cycle === 'n' ? toNumber(form.cycleMonthsText) : Number(form.cycle),
    pay_day: toNumber(form.payDayText),
    start_month: form.start_month,
    end_month: form.end_month || null,
  }
}

// サーバーの項目名を、画面の欄に合わせる
const fieldOfScreen: Record<string, string> = {
  category_id: 'category',
  account_id: 'account',
  cycle_months: 'cycle',
  pay_day: 'payDay',
  start_month: 'start',
  end_month: 'end',
}

// 保存・削除の途中は、ボタンを押せないようにする（二重に保存しないため）
const sending = ref(false)

async function send(action: () => Promise<unknown>, doneMessage: string): Promise<void> {
  sending.value = true
  try {
    await action()
    showToast(doneMessage)
    emit('saved')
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
  void send(() => (r ? updateRecurring(r.id, input) : createRecurring(input)), '保存しました')
}

async function remove(): Promise<void> {
  if (!r) return
  const ok = await confirmDialog(
    'この固定費を消しますか？\nこれまでに自動で記録された収支は残ります。',
    { okLabel: '消す', danger: true },
  )
  if (ok) await send(() => deleteRecurring(r.id), '消しました')
}
</script>

<template>
  <BaseDialog :title="recurring ? '固定費を編集' : '固定費を追加'" @close="emit('close')">
    <form novalidate @submit.prevent="save" @keydown.enter="preventImeEnter">
      <div class="field">
        <label for="rc-name">名前</label>
        <input id="rc-name" v-model="form.name" type="text" placeholder="例：電気代" />
        <span v-if="errors.name" class="field-error">{{ errors.name }}</span>
      </div>

      <div class="field">
        <label for="rc-amount">金額（円）</label>
        <input
          id="rc-amount"
          v-model="form.amountText"
          v-half-width-number
          type="text"
          inputmode="numeric"
        />
        <span v-if="errors.amount" class="field-error">{{ errors.amount }}</span>
      </div>

      <div class="field">
        <label for="rc-category">費目</label>
        <select id="rc-category" v-model.number="form.category_id">
          <option :value="0" disabled>選ぶ</option>
          <option v-for="c in categoryOptions" :key="c.id" :value="c.id">{{ c.name }}</option>
        </select>
        <span v-if="errors.category" class="field-error">{{ errors.category }}</span>
      </div>

      <div class="field">
        <label for="rc-account">引き落とし口座</label>
        <select id="rc-account" v-model.number="form.account_id">
          <option :value="0" disabled>選ぶ</option>
          <option v-for="a in accountOptions" :key="a.id" :value="a.id">
            {{ a.label }}
          </option>
        </select>
        <span v-if="errors.account" class="field-error">{{ errors.account }}</span>
      </div>

      <div class="field">
        <label for="rc-cycle">周期</label>
        <div class="inline">
          <select id="rc-cycle" v-model="form.cycle">
            <option value="1">毎月</option>
            <option value="12">毎年</option>
            <option value="n">〇か月ごと</option>
          </select>
          <template v-if="form.cycle === 'n'">
            <input
              v-model="form.cycleMonthsText"
              v-half-width-number
              type="text"
              inputmode="numeric"
              class="short"
              aria-label="何か月ごとか"
            />
            か月ごと
          </template>
        </div>
        <span v-if="errors.cycle" class="field-error">{{ errors.cycle }}</span>
      </div>

      <div class="field">
        <label for="rc-day">支払い日</label>
        <div class="inline">
          <input
            id="rc-day"
            v-model="form.payDayText"
            v-half-width-number
            type="text"
            inputmode="numeric"
            class="short"
          />
          日
        </div>
        <span class="sub-text">その月にない日（2月31日など）は月末になります。</span>
        <span v-if="errors.payDay" class="field-error">{{ errors.payDay }}</span>
      </div>

      <div class="field">
        <label for="rc-start">開始月</label>
        <input id="rc-start" v-model="form.start_month" type="month" />
        <span v-if="errors.start" class="field-error">{{ errors.start }}</span>
      </div>

      <div class="field">
        <label for="rc-end">終了月（空なら終わりなし）</label>
        <input id="rc-end" v-model="form.end_month" type="month" />
        <span v-if="errors.end" class="field-error">{{ errors.end }}</span>
      </div>

      <p v-if="errors.form" class="field-error" role="alert">{{ errors.form }}</p>
      <div class="form-buttons">
        <button v-if="recurring" type="button" class="danger" :disabled="sending" @click="remove">
          削除
        </button>
        <span v-else />
        <button type="submit" class="primary" :disabled="sending || loading">保存</button>
      </div>
    </form>
  </BaseDialog>
</template>

<style scoped>
.inline {
  display: flex;
  align-items: center;
  gap: 8px;
}

.short {
  width: 80px;
}
</style>
