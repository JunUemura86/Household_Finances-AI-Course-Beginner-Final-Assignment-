<script setup lang="ts">
// SC-09 保険一覧（F-21、F-22、D-4 3-7）
// 一覧・保険料の合計・あと何日はサーバー（API-43）から受け取る。
// 種類での絞り込みと「加入中のみ」は、受け取った全部の保険から画面で行う
import { computed, onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { NAlert, NEmpty, NSelect, NSpin, NSwitch, NTag } from 'naive-ui'
import AppIcon from '@/components/AppIcon.vue'
import HelpButton from '@/components/HelpButton.vue'
import { asApiError } from '@/api/client'
import { fetchInsurances, premiumText, type InsuranceRecord } from '@/api/insurances'
import { fetchInsuranceTypes } from '@/api/settings'
import type { InsuranceType } from '@/types/models'
import { formatYen } from '@/utils/format'

const router = useRouter()
const typeId = ref(0)
const activeOnly = ref(true)

// ---- 読み込み ----
const insurances = ref<InsuranceRecord[]>([])
const totalMonthly = ref(0)
const insuranceTypes = ref<InsuranceType[]>([])
const loading = ref(true)
const loadError = ref('')

onMounted(async () => {
  try {
    const result = await fetchInsurances()
    insurances.value = result.insurances
    totalMonthly.value = result.total_monthly_premium
    loadError.value = ''
  } catch (e) {
    loadError.value = asApiError(e).message
  } finally {
    loading.value = false
  }
  try {
    insuranceTypes.value = await fetchInsuranceTypes()
  } catch {
    // 読めなくても一覧は使える（絞り込みが「すべて」だけになる）
  }
})

const rows = computed(() =>
  insurances.value.filter(
    (ins) =>
      (typeId.value === 0 || ins.insurance_type_id === typeId.value) &&
      (!activeOnly.value || ins.is_active),
  ),
)

// 種類の選択欄（NSelect）の選択肢
const typeOptions = computed(() => [
  { label: 'すべて', value: 0 },
  ...insuranceTypes.value.map((t) => ({ label: t.name, value: t.id })),
])

/**
 * 更新日・満期日の表示。30日以内なら目立たせる（NF-19）。あと何日はサーバーが計算した値
 * 色はホームの「近づいている更新日」と同じ：7日以内は赤、30日以内は黄色
 */
function dateNote(ins: InsuranceRecord): { text: string; soon: boolean; urgent: boolean } | null {
  const candidates = [
    ['更新', ins.renewal_date, ins.renewal_days_left],
    ['満期', ins.maturity_date, ins.maturity_days_left],
  ] as const
  for (const [label, date, days] of candidates) {
    if (!date || days === null) continue
    if (days >= 0 && days <= 30)
      return { text: `${label} あと${days}日`, soon: true, urgent: days <= 7 }
    if (days > 30) {
      return {
        text: `${label} ${date.slice(0, 4)}/${Number(date.slice(5, 7))}`,
        soon: false,
        urgent: false,
      }
    }
  }
  return null
}
</script>

<template>
  <div class="insurances">
    <!-- 絞り込み：種類・加入中のみ -->
    <div class="toolbar">
      <label class="filter-field">
        <span class="filter-label">種類</span>
        <NSelect
          v-model:value="typeId"
          :options="typeOptions"
          size="large"
          class="type-select"
          aria-label="種類で絞り込む"
        />
      </label>
      <!-- NSwitch は label で包んでも文字のクリックが効かないので、文字を押しても切り替える -->
      <div class="switch-field">
        <NSwitch v-model:value="activeOnly" aria-label="加入中のみ" />
        <span aria-hidden="true" @click="activeOnly = !activeOnly">加入中のみ</span>
      </div>
    </div>

    <!-- 保険料の合計（いちばん大事な数字なので、色の付いた帯にする） -->
    <section class="hero" aria-labelledby="total-title">
      <header class="tile-head">
        <span class="icon icon-on-dark" aria-hidden="true"><AppIcon name="shield" /></span>
        <h2 id="total-title" class="tile-title">保険料の合計</h2>
        <span class="chip chip-on-dark">加入中・月あたり</span>
      </header>
      <div class="hero-number">{{ formatYen(totalMonthly) }}</div>
      <p class="label-on-dark hero-note">毎年払いなどの保険も、月あたりに直して足しています</p>
    </section>

    <p class="legend">
      <span class="legend-item">契約者<HelpButton term="contractor" /></span>
      <span class="legend-item">被保険者<HelpButton term="insured" /></span>
      <span class="legend-item">更新日<HelpButton term="renewal_date" /></span>
      <span class="legend-item">満期日<HelpButton term="maturity_date" /></span>
    </p>

    <div v-if="loading" class="loading">
      <NSpin size="small" />
      <span>読み込み中…</span>
    </div>
    <NAlert v-else-if="loadError" type="error" role="alert">{{ loadError }}</NAlert>
    <section v-else class="list-card" aria-label="保険の一覧">
      <div class="list-head">
        <span class="list-title">保険</span>
        <span class="count">{{ rows.length }}件</span>
      </div>
      <ul v-if="rows.length" class="ins-list">
        <li v-for="ins in rows" :key="ins.id">
          <button
            type="button"
            class="ins-row"
            :class="{ ended: !ins.is_active }"
            @click="router.push(`/insurances/${ins.id}`)"
          >
            <span class="kind-box" aria-hidden="true"><AppIcon name="shield" /></span>
            <span class="ins-main">
              <span class="ins-top">
                <span class="ins-name">{{ ins.product_name }}</span>
                <NTag size="small" round :bordered="false" type="success">{{
                  ins.insurance_type_name
                }}</NTag>
                <NTag v-if="!ins.is_active" size="small" round :bordered="false">解約・満期</NTag>
              </span>
              <span class="ins-sub">
                契約者：{{ ins.contractor_name }} ／ 被保険者：{{ ins.insured_name }}
              </span>
            </span>
            <span class="ins-side">
              <span class="premium">{{ premiumText(ins) }}</span>
              <NTag
                v-if="dateNote(ins)?.soon"
                size="small"
                round
                :bordered="false"
                :type="dateNote(ins)?.urgent ? 'error' : 'warning'"
                >{{ dateNote(ins)?.text }}</NTag
              >
              <span v-else-if="dateNote(ins)" class="date-note">{{ dateNote(ins)?.text }}</span>
            </span>
            <AppIcon name="chevronRight" :size="18" class="chevron" />
          </button>
        </li>
      </ul>
      <NEmpty
        v-else-if="insurances.length"
        description="条件に合う保険はありません。"
        class="empty"
      />
      <NEmpty
        v-else
        description="まだ保険がありません。右下の ＋ から登録できます。"
        class="empty"
      />
    </section>

    <button
      type="button"
      class="fab"
      aria-label="保険を登録"
      @click="router.push('/insurances/new')"
    >
      <AppIcon name="plus" :size="28" />
    </button>
  </div>
</template>

<style scoped>
.insurances {
  font-variant-numeric: tabular-nums;
  padding-bottom: 88px; /* 右下の＋ボタンに、いちばん下の行が隠れないように */
}

/* ---- 絞り込み ---- */
.filter-field {
  display: flex;
  align-items: center;
  gap: 8px;
}

.filter-label {
  color: var(--color-sub);
  font-size: 13px;
  font-weight: 600;
}

.type-select {
  width: 180px;
}

.switch-field {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  min-height: 44px;
  cursor: pointer;
}

/* ---- 保険料の合計（色の付いた帯） ---- */
.hero {
  margin-bottom: 12px;
  padding: 20px;
  border-radius: 14px;
  background: linear-gradient(135deg, #2f5d8a 0%, #1f3f63 100%);
  color: #fff;
}

.tile-head {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-bottom: 10px;
}

.tile-title {
  margin: 0;
  font-size: 16px;
  font-weight: 700;
}

.icon {
  display: inline-flex;
  flex: none;
  align-items: center;
  justify-content: center;
  width: 34px;
  height: 34px;
  border-radius: 10px;
}

.chip {
  margin-left: auto;
  padding: 2px 10px;
  border-radius: 999px;
  font-size: 12px;
  white-space: nowrap;
}

.icon-on-dark,
.chip-on-dark {
  background: rgba(255, 255, 255, 0.16);
  color: #fff;
}

.label-on-dark {
  color: rgba(255, 255, 255, 0.75);
  font-size: 13px;
}

.hero-number {
  font-size: 32px;
  font-weight: 700;
  line-height: 1.2;
}

.hero-note {
  margin: 6px 0 0;
}

/* ---- 用語の説明 ---- */
.legend {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0 12px;
  margin: 0 0 8px;
  color: var(--color-sub);
  font-size: 13px;
}

.legend-item {
  display: inline-flex;
  align-items: center;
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

.ins-list {
  margin: 0;
  padding: 0;
  list-style: none;
}

.ins-list > li {
  border-bottom: 1px solid #eef1f5;
}

.ins-list > li:last-child {
  border-bottom: none;
}

.ins-row {
  display: flex;
  align-items: center;
  gap: 14px;
  width: 100%;
  min-height: 72px;
  padding: 12px 16px 12px 20px;
  border: none;
  border-radius: 0;
  background: none;
  color: inherit;
  text-align: left;
  transition: background-color 0.15s;
}

.ins-row:hover {
  background: #f8fafc;
}

/* 解約・満期の保険は、薄くして目立たなくする */
.ins-row.ended {
  opacity: 0.6;
}

.kind-box {
  display: inline-flex;
  flex: none;
  align-items: center;
  justify-content: center;
  width: 42px;
  height: 42px;
  border-radius: 10px;
  background: #e7f5ec;
  color: #1e8e3e;
}

.ended .kind-box {
  background: #f1f4f8;
  color: var(--color-sub);
}

.ins-main {
  display: flex;
  flex: 1;
  flex-direction: column;
  gap: 2px;
  min-width: 0;
}

.ins-top {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 6px 8px;
}

.ins-name {
  font-weight: 600;
}

.ins-sub {
  color: var(--color-sub);
  font-size: 13px;
}

.ins-side {
  display: flex;
  flex: none;
  flex-direction: column;
  align-items: flex-end;
  gap: 4px;
}

.premium {
  font-weight: 700;
}

.date-note {
  color: var(--color-sub);
  font-size: 13px;
}

.chevron {
  color: #a8b3c0;
}

.empty {
  padding: 40px 16px;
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
