<script setup lang="ts">
// SC-07 固定費（F-07、D-4 2-5）：口座から引き落とされる固定費の一覧
import { ref } from 'vue'
import { useRouter } from 'vue-router'
import KakeiboTabs from '@/components/KakeiboTabs.vue'
import { asApiError } from '@/api/client'
import { fetchRecurrings, type RecurringRecord } from '@/api/recurrings'
import { formatYen } from '@/utils/format'
import RecurringFormDialog from './RecurringFormDialog.vue'

const router = useRouter()
const dialogOpen = ref(false)
const editing = ref<RecurringRecord | null>(null)

// ---- 読み込み ----
const recurrings = ref<RecurringRecord[]>([])
const loading = ref(true)
const loadError = ref('')

async function load(): Promise<void> {
  try {
    recurrings.value = await fetchRecurrings()
    loadError.value = ''
  } catch (e) {
    loadError.value = asApiError(e).message
  } finally {
    loading.value = false
  }
}
void load()

/** 「毎月27日」「毎年4月10日」「3か月ごと 31日」のように表す */
function cycleText(r: RecurringRecord): string {
  const day = r.pay_day >= 31 ? '月末' : `${r.pay_day}日`
  if (r.cycle_months === 1) return `毎月${day}`
  if (r.cycle_months === 12) return `毎年${Number(r.start_month.slice(5))}月${day}`
  return `${r.cycle_months}か月ごと ${day}`
}

/** ローンから作られた固定費は、その月の返済予定額を使う（金額はローンの計算ができる段階10から出す） */
function amountText(r: RecurringRecord): string {
  if (r.loan_id) return '返済予定額'
  return formatYen(r.amount ?? 0)
}

/** 保険・ローンから作られた固定費は、ここでは直せない。その保険・ローンの画面に移る */
function open(r: RecurringRecord): void {
  if (r.insurance_id) {
    void router.push(`/insurances/${r.insurance_id}`)
  } else if (r.loan_id) {
    void router.push(`/loans/${r.loan_id}`)
  } else {
    editing.value = r
    dialogOpen.value = true
  }
}

function openNew(): void {
  editing.value = null
  dialogOpen.value = true
}

/** 保存・削除したら、閉じて一覧を読み込み直す */
function onSaved(): void {
  dialogOpen.value = false
  void load()
}
</script>

<template>
  <KakeiboTabs />

  <p class="card notice">
    登録した固定費は、支払い日に自動で収支に記録されます。同じ支出を手で入力すると二重になるので気をつけてください。カードで払う固定費は、ここではなく
    CSV の取り込みで記録します。
  </p>

  <p v-if="loading" class="sub-text">読み込み中…</p>
  <p v-else-if="loadError" class="field-error" role="alert">{{ loadError }}</p>
  <ul v-else-if="recurrings.length" class="list">
    <li v-for="r in recurrings" :key="r.id">
      <button type="button" class="list-row" @click="open(r)">
        <span class="row-main">
          <span class="row-top">
            {{ r.name }}
            <span v-if="r.insurance_id" class="badge">保険から</span>
            <span v-if="r.loan_id" class="badge">ローンから</span>
          </span>
          <span class="sub-text"
            >{{ cycleText(r) }} ・ {{ r.account_label }} ・ {{ r.category_name }}</span
          >
        </span>
        <span class="amount">{{ amountText(r) }}</span>
      </button>
    </li>
  </ul>
  <div v-else class="card">まだ固定費がありません。右下の ＋ から追加できます。</div>

  <p class="sub-text hint">
    「保険から」「ローンから」の固定費は、その保険・ローンの画面で直します。
  </p>

  <button type="button" class="fab" aria-label="固定費を追加" @click="openNew">＋</button>

  <RecurringFormDialog
    v-if="dialogOpen"
    :recurring="editing"
    @close="dialogOpen = false"
    @saved="onSaved"
  />
</template>

<style scoped>
.notice {
  margin: 0 0 16px;
  background: var(--color-primary-light);
  border-color: var(--color-primary-light);
  font-size: 14px;
}

.row-main {
  display: flex;
  flex-direction: column;
  min-width: 0;
}

.row-top {
  display: flex;
  align-items: center;
  gap: 8px;
}

.amount {
  flex-shrink: 0;
  font-weight: 700;
  text-align: right;
}

.hint {
  margin: 12px 0 88px;
}
</style>
