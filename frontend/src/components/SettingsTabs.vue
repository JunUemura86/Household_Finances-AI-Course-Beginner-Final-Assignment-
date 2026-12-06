<script setup lang="ts">
// 設定の画面の上のタブ（口座・カード／選択肢）（D-3 1）
import PillTabs from './PillTabs.vue'

const tabs = [
  { label: '口座・カード', to: '/settings/accounts' },
  { label: '選択肢', to: '/settings/options' },
]
</script>

<template>
  <PillTabs :tabs="tabs" label="設定の画面" />
</template>
