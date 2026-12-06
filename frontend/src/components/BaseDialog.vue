<script setup lang="ts">
// 一覧の上に重ねて出す枠（SC-03 収支の入力・編集、固定費の追加・編集など）
// スマホでは画面いっぱいに、PC では中央に出す。重ねる仕組みは Naive UI の NModal を使う（D-3 4）
// 入力の途中で消えてしまわないよう、閉じるのは ✕ ボタンだけにする（枠の外を押しても、Esc でも閉じない）
import { NModal } from 'naive-ui'
import AppIcon from './AppIcon.vue'

defineProps<{ title: string }>()
const emit = defineEmits<{ close: [] }>()
</script>

<template>
  <NModal :show="true" :mask-closable="false" :close-on-esc="false" :auto-focus="false">
    <div class="dialog" role="dialog" aria-modal="true" :aria-label="title">
      <header class="dialog-header">
        <h2 class="dialog-title">{{ title }}</h2>
        <button type="button" class="close-button" aria-label="閉じる" @click="emit('close')">
          <AppIcon name="close" />
        </button>
      </header>
      <div class="dialog-body">
        <slot />
      </div>
    </div>
  </NModal>
</template>

<style scoped>
.dialog {
  display: flex;
  flex-direction: column;
  width: 100vw;
  height: 100dvh;
  background: var(--color-surface);
}

.dialog-header {
  display: flex;
  flex: none;
  align-items: center;
  justify-content: space-between;
  padding: 10px 8px 10px 20px;
  border-bottom: 1px solid #eef1f5;
}

.dialog-title {
  margin: 0;
  font-size: 18px;
  font-weight: 700;
}

.close-button {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 44px;
  padding: 0;
  border: none;
  border-radius: 10px;
  background: none;
  color: var(--color-sub);
}

.close-button:hover {
  background: #f1f4f8;
  color: var(--color-text);
}

.dialog-body {
  flex: 1;
  overflow-y: auto;
  padding: 20px;
  /* スマホでは枠が画面いっぱいに出るので、いちばん下の保存ボタンが Chrome などのバーに
     隠れないよう、下に大きめの余白を取る（App.vue の .content と同じ考え方） */
  padding-bottom: calc(120px + env(safe-area-inset-bottom));
}

@media (min-width: 768px) {
  .dialog {
    width: min(560px, calc(100vw - 48px));
    height: auto;
    max-height: 90vh;
    border-radius: 16px;
    box-shadow:
      0 12px 32px rgba(16, 24, 40, 0.18),
      0 2px 6px rgba(16, 24, 40, 0.08);
    overflow: hidden;
  }

  .dialog-body {
    padding: 20px 24px 24px;
  }
}
</style>
