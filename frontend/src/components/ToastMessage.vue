<script setup lang="ts">
// 完了のお知らせ（D-3 3）
import { toastState } from './useToast'
</script>

<template>
  <div class="toast-area" role="status" aria-live="polite">
    <Transition name="fade">
      <div v-if="toastState.visible" class="toast">{{ toastState.message }}</div>
    </Transition>
  </div>
</template>

<style scoped>
.toast-area {
  position: fixed;
  left: 0;
  right: 0;
  bottom: 24px;
  z-index: 400;
  display: flex;
  justify-content: center;
  padding: 0 16px;
  pointer-events: none;
}

.toast {
  padding: 12px 20px;
  border-radius: var(--radius);
  background: var(--color-text);
  color: #fff;
  box-shadow: var(--shadow);
}

.fade-enter-active,
.fade-leave-active {
  transition: opacity 0.2s;
}

.fade-enter-from,
.fade-leave-to {
  opacity: 0;
}
</style>
