<script setup lang="ts">
// SC-09 保険一覧（F-21、F-22）
// 種類での絞り込みと「加入中のみ」は、受け取った全部の保険から画面で行う（D-4 3-7）
import { computed, ref } from 'vue'
import { useRouter } from 'vue-router'
import HelpButton from '@/components/HelpButton.vue'
import { mockDb } from '@/mock/data'
import {
  activeInsuranceTypes,
  insuranceTypeName,
  memberName,
  monthlyPremium,
  premiumText,
} from '@/mock/api'
import type { Insurance } from '@/types/models'
import { daysUntil } from '@/utils/date'
import { formatYen } from '@/utils/format'

const router = useRouter()
const typeId = ref(0)
const activeOnly = ref(true)

const rows = computed(() =>
  mockDb.insurances.filter(
    (ins) =>
      (typeId.value === 0 || ins.insurance_type_id === typeId.value) &&
      (!activeOnly.value || ins.is_active),
  ),
)

// 保険料の合計は、加入中の保険だけを「月あたり」に直して足す（F-21）
const totalMonthly = computed(() =>
  mockDb.insurances.filter((ins) => ins.is_active).reduce((s, ins) => s + monthlyPremium(ins), 0),
)

/** 更新日・満期日の表示。30日以内なら目立たせる（NF-19） */
function dateNote(ins: Insurance): { text: string; soon: boolean } | null {
  const candidates = [
    ['更新', ins.renewal_date],
    ['満期', ins.maturity_date],
  ] as const
  for (const [label, date] of candidates) {
    if (!date) continue
    const days = daysUntil(date)
    if (days >= 0 && days <= 30) return { text: `${label} あと${days}日`, soon: true }
    if (days > 30) {
      return { text: `${label} ${date.slice(0, 4)}/${Number(date.slice(5, 7))}`, soon: false }
    }
  }
  return null
}
</script>

<template>
  <div class="toolbar">
    <select v-model.number="typeId" aria-label="種類で絞り込む">
      <option :value="0">種類：すべて</option>
      <option v-for="t in activeInsuranceTypes()" :key="t.id" :value="t.id">{{ t.name }}</option>
    </select>
    <label class="check"> <input v-model="activeOnly" type="checkbox" /> 加入中のみ </label>
  </div>

  <div class="card total">
    保険料の合計（加入中・月あたり）
    <strong>{{ formatYen(totalMonthly) }}</strong>
    <span class="sub-text">毎年払いなどの保険も、月あたりに直して足しています</span>
  </div>

  <p class="sub-text legend">
    契約者<HelpButton term="contractor" />・被保険者<HelpButton term="insured" />・更新日<HelpButton
      term="renewal_date"
    />・満期日<HelpButton term="maturity_date" />
  </p>

  <ul v-if="rows.length" class="list">
    <li v-for="ins in rows" :key="ins.id">
      <button type="button" class="list-row" @click="router.push(`/insurances/${ins.id}`)">
        <span class="row-main">
          <span class="row-top">
            {{ ins.product_name }}
            <span class="badge">{{ insuranceTypeName(ins.insurance_type_id) }}</span>
            <span v-if="!ins.is_active" class="badge ended">解約・満期</span>
          </span>
          <span class="sub-text">
            契約者：{{ memberName(ins.contractor_member_id) }} ／ 被保険者：{{ ins.insured_name }}
          </span>
        </span>
        <span class="row-side">
          <span>{{ premiumText(ins) }}</span>
          <span v-if="dateNote(ins)" class="date-note" :class="{ soon: dateNote(ins)?.soon }">{{
            dateNote(ins)?.text
          }}</span>
        </span>
      </button>
    </li>
  </ul>
  <div v-else class="card">条件に合う保険はありません。</div>

  <div class="bottom-space" />
  <button type="button" class="fab" aria-label="保険を登録" @click="router.push('/insurances/new')">
    ＋
  </button>
</template>

<style scoped>
.check {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  min-height: 44px;
}

.check input {
  width: 20px;
  height: 20px;
  min-height: auto;
}

.total {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  gap: 4px 12px;
  margin-bottom: 8px;
}

.total strong {
  font-size: 20px;
}

.legend {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  margin: 8px 0;
}

.row-main {
  display: flex;
  flex-direction: column;
  min-width: 0;
}

.row-top {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 6px;
}

.badge.ended {
  background: var(--color-bg);
  color: var(--color-sub);
}

.row-side {
  display: flex;
  flex-direction: column;
  align-items: flex-end;
  flex-shrink: 0;
  font-size: 14px;
}

.date-note {
  color: var(--color-sub);
}

.date-note.soon {
  color: var(--color-danger);
  font-weight: 700;
}

.bottom-space {
  height: 88px;
}
</style>
