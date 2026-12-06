<script setup lang="ts">
// 画面の上のタブの見た目（家計簿・設定で使う）（D-3 1・4）
// 角の丸い枠の中に並べ、選んでいるタブは白く浮き上がらせる
defineProps<{
  tabs: { label: string; to: string }[]
  /** 読み上げ用の名前（例：家計簿の画面） */
  label: string
}>()
</script>

<template>
  <nav class="tabs" :aria-label="label">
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
  gap: 4px;
  margin: 0 0 20px;
  padding: 4px;
  border-radius: 12px;
  background: #e9edf3;
}

.tab {
  flex: 1;
  display: flex;
  align-items: center;
  justify-content: center;
  min-height: 44px;
  padding: 0 12px;
  border-radius: 9px;
  color: var(--color-sub);
  font-size: 15px;
  font-weight: 600;
  text-decoration: none;
  white-space: nowrap;
  transition:
    background 0.15s,
    color 0.15s;
}

.tab:hover {
  color: var(--color-text);
}

.tab.active {
  background: #fff;
  color: var(--color-primary);
  box-shadow:
    0 1px 2px rgba(16, 24, 40, 0.08),
    0 1px 6px rgba(16, 24, 40, 0.06);
}

@media (min-width: 768px) {
  .tabs {
    display: inline-flex;
  }

  .tab {
    flex: 0 0 auto;
    padding: 0 24px;
  }
}
</style>
