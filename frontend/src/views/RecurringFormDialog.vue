<script setup lang="ts">
// 固定費の追加・編集（SC-07 の上に重ねて表示）（F-07）
import { reactive, ref } from 'vue'
import BaseDialog from '@/components/BaseDialog.vue'
import { confirmDialog } from '@/components/useConfirm'
import { showToast } from '@/components/useToast'
import { mockDb, nextId } from '@/mock/data'
import { activeAccounts, expenseCategories } from '@/mock/api'
import type { Recurring } from '@/types/models'
import { monthOf, today } from '@/utils/date'
import { preventImeEnter } from '@/utils/ime'
import { parseInteger } from '@/utils/number'
import { vHalfWidthNumber } from '@/components/halfWidthNumber'

const props = defineProps<{ recurring: Recurring | null }>()
const emit = defineEmits<{ close: [] }>()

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

// 全角の数字でも読める
const isInt = (text: string) => (parseInteger(text) ?? -1) >= 0
const toInt = (text: string) => parseInteger(text) ?? 0

function validate(): boolean {
  const e: Record<string, string> = {}
  if (!form.name.trim()) e.name = '名前を入力してください'
  if (!isInt(form.amountText) || toInt(form.amountText) <= 0)
    e.amount = '金額を数字で入力してください'
  if (form.category_id === 0) e.category = '費目を選んでください'
  if (form.account_id === 0) e.account = '引き落とし口座を選んでください'
  if (form.cycle === 'n' && (!isInt(form.cycleMonthsText) || toInt(form.cycleMonthsText) < 1))
    e.cycle = '何か月ごとかを数字で入力してください'
  if (!isInt(form.payDayText) || toInt(form.payDayText) < 1 || toInt(form.payDayText) > 31)
    e.payDay = '支払い日は 1〜31 で入力してください'
  if (!form.start_month) e.start = '開始月を入力してください'
  if (form.end_month && form.end_month < form.start_month)
    e.end = '終了月は開始月より後にしてください'
  errors.value = e
  return Object.keys(e).length === 0
}

function save(): void {
  if (!validate()) return
  const data: Omit<Recurring, 'id'> = {
    name: form.name.trim(),
    amount: toInt(form.amountText),
    category_id: form.category_id,
    account_id: form.account_id,
    cycle_months: form.cycle === 'n' ? toInt(form.cycleMonthsText) : Number(form.cycle),
    pay_day: toInt(form.payDayText),
    start_month: form.start_month,
    end_month: form.end_month || null,
    insurance_id: null,
    loan_id: null,
  }
  const target = mockDb.recurrings.find((x) => x.id === props.recurring?.id)
  if (target) Object.assign(target, data)
  else mockDb.recurrings.push({ id: nextId(mockDb.recurrings), ...data })
  showToast('保存しました')
  emit('close')
}

async function remove(): Promise<void> {
  const ok = await confirmDialog(
    'この固定費を消しますか？\nこれまでに自動で記録された収支は残ります。',
    { okLabel: '消す', danger: true },
  )
  if (!ok) return
  const index = mockDb.recurrings.findIndex((x) => x.id === props.recurring?.id)
  if (index >= 0) mockDb.recurrings.splice(index, 1)
  showToast('消しました')
  emit('close')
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
          <option v-for="c in expenseCategories()" :key="c.id" :value="c.id">{{ c.name }}</option>
        </select>
        <span v-if="errors.category" class="field-error">{{ errors.category }}</span>
      </div>

      <div class="field">
        <label for="rc-account">引き落とし口座</label>
        <select id="rc-account" v-model.number="form.account_id">
          <option :value="0" disabled>選ぶ</option>
          <option v-for="a in activeAccounts()" :key="a.id" :value="a.id">
            {{ a.bank_name }} {{ a.label }}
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

      <div class="form-buttons">
        <button v-if="recurring" type="button" class="danger" @click="remove">削除</button>
        <span v-else />
        <button type="submit" class="primary">保存</button>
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
