<script setup lang="ts">
// 完了のお知らせ（D-3 3）。画面の上に、緑の ✓ 付きの白いカードで数秒だけ出す（D-3 4）
// スマホでは下に出すと Chrome などのバーと重なるので、上に出す
import AppIcon from './AppIcon.vue'
import { toastState } from './useToast'
</script>

<template>
  <div class="toast-area" role="status" aria-live="polite">
    <Transition name="slide">
      <div v-if="toastState.visible" class="toast">
        <span class="check" aria-hidden="true"><AppIcon name="check" :size="16" /></span>
        <span>{{ toastState.message }}</span>
      </div>
    </Transition>
  </div>
</template>

<style scoped>
.toast-area {
  position: fixed;
  top: 68px; /* スマホの上の帯（56px）の下 */
  left: 0;
  right: 0;
  z-index: 3000; /* 入力の枠（NModal）よりも上に出す */
  display: flex;
  justify-content: center;
  padding: 0 16px;
  pointer-events: none;
}

.toast {
  display: flex;
  align-items: center;
  gap: 10px;
  max-width: 100%;
  padding: 12px 20px 12px 14px;
  border: 1px solid #e6eaf0;
  border-radius: 12px;
  background: #fff;
  color: var(--color-text);
  font-size: 15px;
  box-shadow:
    0 8px 24px rgba(16, 24, 40, 0.14),
    0 2px 6px rgba(16, 24, 40, 0.06);
}

.check {
  display: inline-flex;
  flex: none;
  align-items: center;
  justify-content: center;
  width: 24px;
  height: 24px;
  border-radius: 50%;
  background: var(--color-income);
  color: #fff;
}

.check :deep(.app-icon) {
  stroke-width: 2.6;
}

.slide-enter-active,
.slide-leave-active {
  transition:
    opacity 0.2s,
    transform 0.2s;
}

.slide-enter-from,
.slide-leave-to {
  opacity: 0;
  transform: translateY(-8px);
}

@media (min-width: 768px) {
  .toast-area {
    top: 24px;
  }
}
</style>
