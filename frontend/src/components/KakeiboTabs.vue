<script setup lang="ts">
// 家計簿の画面の上のタブ（収支・レポート・予算・固定費）（D-3 1）
const tabs = [
  { label: '収支', to: '/transactions' },
  { label: 'レポート', to: '/reports' },
  { label: '予算', to: '/budgets' },
  { label: '固定費', to: '/recurrings' },
]
</script>

<template>
  <nav class="tabs" aria-label="家計簿の画面">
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
