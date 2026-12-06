<script setup lang="ts">
// SC-07 固定費（F-07、D-4 2-5）：口座から引き落とされる固定費の一覧
import { ref } from 'vue'
import { useRouter } from 'vue-router'
import { NAlert, NEmpty, NSpin, NTag } from 'naive-ui'
import AppIcon, { type IconName } from '@/components/AppIcon.vue'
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

/** 左の箱のアイコン：保険から＝盾、ローンから＝家、それ以外＝口座（銀行） */
const iconOf = (r: RecurringRecord): IconName =>
  r.insurance_id ? 'shield' : r.loan_id ? 'house' : 'bank'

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
  <div class="recurrings">
    <KakeiboTabs />

    <NAlert type="info" :show-icon="false" class="notice">
      登録した固定費は、支払い日に自動で収支に記録されます。同じ支出を手で入力すると二重になるので気をつけてください。カードで払う固定費は、ここではなく
      CSV の取り込みで記録します。
    </NAlert>

    <div v-if="loading" class="loading">
      <NSpin size="small" />
      <span>読み込み中…</span>
    </div>
    <NAlert v-else-if="loadError" type="error" role="alert">{{ loadError }}</NAlert>
    <section v-else class="list-card" aria-label="固定費の一覧">
      <div class="list-head">
        <span class="list-title">固定費</span>
        <span class="count">{{ recurrings.length }}件</span>
      </div>
      <ul v-if="recurrings.length" class="rc-list">
        <li v-for="r in recurrings" :key="r.id">
          <button type="button" class="rc-row" @click="open(r)">
            <span class="kind-box" :class="`kind-${iconOf(r)}`" aria-hidden="true">
              <AppIcon :name="iconOf(r)" />
            </span>
            <span class="rc-main">
              <span class="rc-top">
                <span class="rc-name">{{ r.name }}</span>
                <NTag v-if="r.insurance_id" size="small" round :bordered="false" type="success"
                  >保険から</NTag
                >
                <NTag v-if="r.loan_id" size="small" round :bordered="false" type="warning"
                  >ローンから</NTag
                >
              </span>
              <span class="rc-sub">
                <span class="cycle">{{ cycleText(r) }}</span>
                {{ r.account_label }} ・ {{ r.category_name }}
              </span>
            </span>
            <span class="amount" :class="{ 'amount-loan': r.loan_id }">{{ amountText(r) }}</span>
            <AppIcon name="chevronRight" :size="18" class="chevron" />
          </button>
        </li>
      </ul>
      <NEmpty
        v-else
        description="まだ固定費がありません。右下の ＋ から追加できます。"
        class="empty"
      />
    </section>

    <p class="hint">「保険から」「ローンから」の固定費は、その保険・ローンの画面で直します。</p>

    <button type="button" class="fab" aria-label="固定費を追加" @click="openNew">
      <AppIcon name="plus" :size="28" />
    </button>

    <RecurringFormDialog
      v-if="dialogOpen"
      :recurring="editing"
      @close="dialogOpen = false"
      @saved="onSaved"
    />
  </div>
</template>

<style scoped>
.recurrings {
  font-variant-numeric: tabular-nums;
  padding-bottom: 88px; /* 右下の＋ボタンに、いちばん下の文が隠れないように */
}

.notice {
  margin-bottom: 16px;
  font-size: 14px;
}

.loading {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 8px;
  padding: 32px;
  color: var(--color-sub);
}

/* ---- 一覧のカード（収支一覧と同じ見た目） ---- */
.list-card {
  overflow: hidden;
  border: 1px solid #e6eaf0;
  border-radius: 14px;
  background: #fff;
  box-shadow:
    0 1px 2px rgba(16, 24, 40, 0.04),
    0 4px 12px rgba(16, 24, 40, 0.06);
}

.list-head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  min-height: 48px;
  padding: 0 20px;
  border-bottom: 1px solid #e6eaf0;
  background: #f8fafc;
}

.list-title {
  font-size: 14px;
  font-weight: 700;
}

.count {
  color: var(--color-sub);
  font-size: 13px;
}

.rc-list {
  margin: 0;
  padding: 0;
  list-style: none;
}

.rc-list > li {
  border-bottom: 1px solid #eef1f5;
}

.rc-list > li:last-child {
  border-bottom: none;
}

.rc-row {
  display: flex;
  align-items: center;
  gap: 14px;
  width: 100%;
  min-height: 68px;
  padding: 10px 16px 10px 20px;
  border: none;
  border-radius: 0;
  background: none;
  color: inherit;
  text-align: left;
  transition: background-color 0.15s;
}

.rc-row:hover {
  background: #f8fafc;
}

/* 左の箱：口座＝青、保険＝緑、ローン＝オレンジ */
.kind-box {
  display: inline-flex;
  flex: none;
  align-items: center;
  justify-content: center;
  width: 42px;
  height: 42px;
  border-radius: 10px;
}

.kind-bank {
  background: var(--color-primary-light);
  color: var(--color-primary);
}

.kind-shield {
  background: #e7f5ec;
  color: #1e8e3e;
}

.kind-house {
  background: #fdf1e5;
  color: #d9822b;
}

.rc-main {
  display: flex;
  flex: 1;
  flex-direction: column;
  gap: 2px;
  min-width: 0;
}

.rc-top {
  display: flex;
  align-items: center;
  gap: 8px;
  min-width: 0;
}

.rc-name {
  overflow: hidden;
  font-weight: 600;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.rc-sub {
  overflow: hidden;
  color: var(--color-sub);
  font-size: 13px;
  text-overflow: ellipsis;
  white-space: nowrap;
}

/* 周期（毎月27日など）は、小さな四角のラベルで目立たせる */
.cycle {
  margin-right: 6px;
  padding: 1px 6px;
  border-radius: 4px;
  background: #f1f4f8;
  color: var(--color-text);
  font-weight: 600;
}

.amount {
  flex: none;
  font-size: 17px;
  font-weight: 700;
}

.amount-loan {
  color: var(--color-sub);
  font-size: 14px;
  font-weight: 600;
}

.chevron {
  color: #a8b3c0;
}

.empty {
  padding: 40px 16px;
}

.hint {
  margin: 12px 4px 0;
  color: var(--color-sub);
  font-size: 13px;
}

/* ---- 右下の＋ボタン（収支一覧と同じ） ---- */
.fab {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  box-shadow: 0 6px 16px rgba(47, 93, 138, 0.4);
  transition:
    transform 0.15s,
    background-color 0.15s;
}

.fab:hover {
  background: var(--color-primary-dark);
  transform: translateY(-2px);
}
</style>
