<script setup lang="ts">
// 設定の画面の上のタブ（口座・カード／選択肢）（D-3 1）
const tabs = [
  { label: '口座・カード', to: '/settings/accounts' },
  { label: '選択肢', to: '/settings/options' },
]
</script>

<template>
  <nav class="tabs" aria-label="設定の画面">
    <RouterLink
      v-for="tab in tabs"
      :key="tab.to"
      :to="tab.to"
      class="tab"
      exact-active-class="active"
    >
      {{ tab.label }}
    </RouterLink>
  </nav>
</template>

<style scoped>
.tabs {
  display: flex;
  margin: 0 0 16px;
  border-bottom: 1px solid var(--color-border);
}

.tab {
  flex: 1;
  display: flex;
  align-items: center;
  justify-content: center;
  min-height: 44px;
  color: var(--color-sub);
  text-decoration: none;
}

.tab.active {
  color: var(--color-primary);
  font-weight: 700;
  box-shadow: inset 0 -3px 0 var(--color-primary);
}

@media (min-width: 768px) {
  .tab {
    flex: 0 0 auto;
    padding: 0 24px;
  }
}
</style>
