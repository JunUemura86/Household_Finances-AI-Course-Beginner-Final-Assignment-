<script setup lang="ts">
// 名義の切り替え（夫婦合計／夫／妻）。SC-01・SC-02・SC-05・SC-08 だけに出す（D-3 2）
import { computed } from 'vue'
import { mockDb } from '@/mock/data'
import { filters } from './useFilters'

const value = computed({
  get: () => (filters.memberId === null ? '' : String(filters.memberId)),
  set: (v: string) => {
    filters.memberId = v === '' ? null : Number(v)
  },
})
</script>

<template>
  <select v-model="value" class="member-switch" aria-label="名義">
    <option value="">夫婦合計</option>
    <option v-for="m in mockDb.members" :key="m.id" :value="String(m.id)">{{ m.name }}</option>
  </select>
</template>

<style scoped>
.member-switch {
  min-width: 120px;
}
</style>
