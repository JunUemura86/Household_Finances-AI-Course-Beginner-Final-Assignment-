<script setup lang="ts">
// 月の切り替え（◀ 2026年11月 ▶）。今月より先には進めない
import { computed } from 'vue'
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
    <button type="button" class="arrow" aria-label="前の月" @click="move(-1)">◀</button>
    <span class="month" aria-live="polite">{{ formatMonth(filters.month) }}</span>
    <button
      type="button"
      class="arrow"
      aria-label="次の月"
      :disabled="isThisMonth"
      @click="move(1)"
    >
      ▶
    </button>
  </div>
</template>

<style scoped>
.month-switcher {
  display: inline-flex;
  align-items: center;
  gap: 4px;
}

.arrow {
  width: 44px;
  padding: 0;
  color: var(--color-primary);
}

.arrow:disabled {
  color: var(--color-border);
  cursor: default;
}

.month {
  min-width: 120px;
  text-align: center;
  font-size: 18px;
  font-weight: 700;
}
</style>
