<script setup lang="ts">
// 家計簿の画面の上のタブ（収支・レポート・予算・固定費）（D-3 1）
import PillTabs from './PillTabs.vue'

const tabs = [
  { label: '収支', to: '/transactions' },
  { label: 'レポート', to: '/reports' },
  { label: '予算', to: '/budgets' },
  { label: '固定費', to: '/recurrings' },
]
</script>

<template>
  <PillTabs :tabs="tabs" label="家計簿の画面" />
</template>
