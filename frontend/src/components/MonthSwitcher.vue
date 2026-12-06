<script setup lang="ts">
// 月の切り替え（‹ 2026年11月 ›）。今月より先には進めない
// 丸いボタンは Naive UI の NButton を使う（D-3 4）
import { computed } from 'vue'
import { NButton } from 'naive-ui'
import AppIcon from './AppIcon.vue'
import { addMonths, monthOf, today } from '@/utils/date'
import { formatMonth } from '@/utils/format'
import { filters } from './useFilters'

const thisMonth = monthOf(today())
const isThisMonth = computed(() => filters.month >= thisMonth)

function move(n: number): void {
  filters.month = addMonths(filters.month, n)
}
</script>

<template>
  <div class="month-switcher">
    <NButton circle secondary size="large" aria-label="前の月" @click="move(-1)">
      <template #icon><AppIcon name="chevronLeft" /></template>
    </NButton>
    <span class="month" aria-live="polite">{{ formatMonth(filters.month) }}</span>
    <NButton
      circle
      secondary
      size="large"
      aria-label="次の月"
      :disabled="isThisMonth"
      @click="move(1)"
    >
      <template #icon><AppIcon name="chevronRight" /></template>
    </NButton>
  </div>
</template>

<style scoped>
.month-switcher {
  display: inline-flex;
  align-items: center;
  gap: 8px;
}

.month {
  min-width: 128px;
  text-align: center;
  font-size: 18px;
  font-weight: 700;
  font-variant-numeric: tabular-nums;
}
</style>
