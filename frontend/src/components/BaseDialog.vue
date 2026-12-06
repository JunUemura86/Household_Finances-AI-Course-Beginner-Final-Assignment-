<script setup lang="ts">
// 一覧の上に重ねて出す枠（SC-03 収支の入力・編集、固定費の追加・編集など）
// スマホでは画面いっぱいに、PC では中央に出す
// 入力の途中で消えてしまわないよう、閉じるのは ✕ ボタンだけにする（枠の外を押しても閉じない）
defineProps<{ title: string }>()
const emit = defineEmits<{ close: [] }>()
</script>

<template>
  <Teleport to="body">
    <div class="backdrop">
      <div class="dialog" role="dialog" aria-modal="true" :aria-label="title">
        <header class="dialog-header">
          <h2 class="dialog-title">{{ title }}</h2>
          <button type="button" class="close-button" aria-label="閉じる" @click="emit('close')">
            ✕
          </button>
        </header>
        <div class="dialog-body">
          <slot />
        </div>
      </div>
    </div>
  </Teleport>
</template>

<style scoped>
.backdrop {
  position: fixed;
  inset: 0;
  z-index: 150;
  display: flex;
  align-items: stretch;
  justify-content: center;
  background: rgba(31, 41, 51, 0.45);
}

.dialog {
  display: flex;
  flex-direction: column;
  width: 100%;
  background: var(--color-surface);
}

.dialog-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 8px 8px 8px 16px;
  border-bottom: 1px solid var(--color-border);
}

.dialog-title {
  margin: 0;
  font-size: 18px;
}

.close-button {
  width: 44px;
  padding: 0;
  border: none;
  background: none;
  font-size: 18px;
}

.dialog-body {
  flex: 1;
  overflow-y: auto;
  padding: 16px;
  /* スマホでは枠が画面いっぱいに出るので、いちばん下の保存ボタンが Chrome などのバーに
     隠れないよう、下に大きめの余白を取る（App.vue の .content と同じ考え方） */
  padding-bottom: calc(120px + env(safe-area-inset-bottom));
}

@media (min-width: 768px) {
  .backdrop {
    align-items: center;
    padding: 24px;
  }

  .dialog-body {
    padding-bottom: 16px;
  }

  .dialog {
    width: min(520px, 100%);
    max-height: 90vh;
    border-radius: var(--radius);
    box-shadow: var(--shadow);
  }
}
</style>
