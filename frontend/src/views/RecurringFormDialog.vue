<script setup lang="ts">
// 固定費の追加・編集（SC-07 の上に重ねて表示）（F-07、D-4 2-5）
// 入力の確かめはサーバーが行い、間違いは項目の横に出す（D-4 1-5）
import { computed, onMounted, reactive, ref } from 'vue'
import { NAlert, NButton, NDatePicker, NInput, NRadioButton, NRadioGroup, NSelect } from 'naive-ui'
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
import { parseInteger, toHalfWidthNumber } from '@/utils/number'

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

// 選択欄（NSelect）の選択肢。まだ選んでいない（0）ときは null を渡して「選ぶ」の案内を出す
const categorySelectOptions = computed(() =>
  categoryOptions.value.map((c) => ({ label: c.name, value: c.id })),
)
const accountSelectOptions = computed(() =>
  accountOptions.value.map((a) => ({ label: a.label, value: a.id })),
)

/** 数字の欄から離れたときに、全角の数字を半角に書き換える（入力中は日本語入力の変換を邪魔しないよう書き換えない） */
function toHalfWidth(key: 'amountText' | 'cycleMonthsText' | 'payDayText'): void {
  form[key] = toHalfWidthNumber(form[key])
}

// 間違いがある欄は、枠を赤くする
const statusOf = (key: string) => (errors.value[key] ? 'error' : undefined)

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
    <form novalidate class="rc-form" @submit.prevent="save" @keydown.enter="preventImeEnter">
      <div class="field">
        <label for="rc-name">名前</label>
        <NInput
          v-model:value="form.name"
          size="large"
          placeholder="例：電気代"
          :status="statusOf('name')"
          :input-props="{ id: 'rc-name' }"
        />
        <span v-if="errors.name" class="field-error">{{ errors.name }}</span>
      </div>

      <div class="field">
        <label for="rc-amount">金額</label>
        <NInput
          v-model:value="form.amountText"
          size="large"
          class="number-input amount-input"
          :status="statusOf('amount')"
          :input-props="{ id: 'rc-amount', inputmode: 'numeric' }"
          @blur="toHalfWidth('amountText')"
        >
          <template #suffix>円</template>
        </NInput>
        <span v-if="errors.amount" class="field-error">{{ errors.amount }}</span>
      </div>

      <div class="two-columns">
        <div class="field">
          <span id="rc-category-label" class="field-label">費目</span>
          <NSelect
            :value="form.category_id || null"
            :options="categorySelectOptions"
            size="large"
            placeholder="選ぶ"
            :status="statusOf('category')"
            aria-labelledby="rc-category-label"
            @update:value="(v: number | null) => (form.category_id = v ?? 0)"
          />
          <span v-if="errors.category" class="field-error">{{ errors.category }}</span>
        </div>

        <div class="field">
          <span id="rc-account-label" class="field-label">引き落とし口座</span>
          <NSelect
            :value="form.account_id || null"
            :options="accountSelectOptions"
            size="large"
            placeholder="選ぶ"
            :status="statusOf('account')"
            aria-labelledby="rc-account-label"
            @update:value="(v: number | null) => (form.account_id = v ?? 0)"
          />
          <span v-if="errors.account" class="field-error">{{ errors.account }}</span>
        </div>
      </div>

      <div class="field">
        <span class="field-label">周期</span>
        <NRadioGroup v-model:value="form.cycle" size="large" class="cycle-switch" aria-label="周期">
          <NRadioButton value="1">毎月</NRadioButton>
          <NRadioButton value="12">毎年</NRadioButton>
          <NRadioButton value="n">〇か月ごと</NRadioButton>
        </NRadioGroup>
        <div v-if="form.cycle === 'n'" class="inline">
          <NInput
            v-model:value="form.cycleMonthsText"
            size="large"
            class="number-input short"
            :status="statusOf('cycle')"
            :input-props="{ inputmode: 'numeric', 'aria-label': '何か月ごとか' }"
            @blur="toHalfWidth('cycleMonthsText')"
          />
          か月ごと
        </div>
        <span v-if="errors.cycle" class="field-error">{{ errors.cycle }}</span>
      </div>

      <div class="field">
        <label for="rc-day">支払い日</label>
        <div class="inline">
          <NInput
            v-model:value="form.payDayText"
            size="large"
            class="number-input short"
            :status="statusOf('payDay')"
            :input-props="{ id: 'rc-day', inputmode: 'numeric' }"
            @blur="toHalfWidth('payDayText')"
          />
          日
        </div>
        <span class="sub-text">その月にない日（2月31日など）は月末になります。</span>
        <span v-if="errors.payDay" class="field-error">{{ errors.payDay }}</span>
      </div>

      <div class="two-columns">
        <div class="field">
          <label for="rc-start">開始月</label>
          <NDatePicker
            v-model:formatted-value="form.start_month"
            type="month"
            value-format="yyyy-MM"
            format="yyyy年M月"
            size="large"
            input-readonly
            :status="statusOf('start')"
            :input-props="{ id: 'rc-start' }"
          />
          <span v-if="errors.start" class="field-error">{{ errors.start }}</span>
        </div>

        <div class="field">
          <label for="rc-end">終了月（空なら終わりなし）</label>
          <NDatePicker
            :formatted-value="form.end_month || null"
            type="month"
            value-format="yyyy-MM"
            format="yyyy年M月"
            size="large"
            input-readonly
            clearable
            placeholder="終わりなし"
            :status="statusOf('end')"
            :input-props="{ id: 'rc-end' }"
            @update:formatted-value="(v: string | null) => (form.end_month = v ?? '')"
          />
          <span v-if="errors.end" class="field-error">{{ errors.end }}</span>
        </div>
      </div>

      <NAlert v-if="errors.form" type="error" role="alert" class="form-error">{{
        errors.form
      }}</NAlert>
      <div class="form-buttons">
        <NButton
          v-if="recurring"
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
.rc-form {
  font-variant-numeric: tabular-nums;
}

/* 費目と口座、開始月と終了月：PC では横に2つ並べる */
.two-columns {
  display: grid;
  gap: 0 12px;
}

@media (min-width: 560px) {
  .two-columns {
    grid-template-columns: 1fr 1fr;
  }
}

.cycle-switch {
  display: flex;
}

.cycle-switch :deep(.n-radio-button) {
  flex: 1;
  text-align: center;
}

.inline {
  display: flex;
  align-items: center;
  gap: 8px;
  margin-top: 4px;
}

.number-input :deep(input) {
  text-align: right;
}

.amount-input :deep(input) {
  font-weight: 700;
}

.short {
  width: 96px;
}

.form-error {
  margin-top: 8px;
}

.save-button {
  min-width: 120px;
}
</style>
