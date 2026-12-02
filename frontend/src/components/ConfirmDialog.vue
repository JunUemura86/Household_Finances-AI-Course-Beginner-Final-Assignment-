<script setup lang="ts">
// 確認画面（D-3 3、NF-14）
import { nextTick, ref, watch } from 'vue'
import { answerConfirm, confirmState } from './useConfirm'

const cancelButton = ref<HTMLButtonElement | null>(null)

// 開いたら「やめる」にフォーカスを当てる（うっかり消さないように）
watch(
  () => confirmState.open,
  async (open) => {
    if (open) {
      await nextTick()
      cancelButton.value?.focus()
    }
  },
)
</script>

<template>
  <div
    v-if="confirmState.open"
    class="backdrop"
    @click.self="answerConfirm(false)"
    @keydown.esc="answerConfirm(false)"
  >
    <div class="dialog" role="alertdialog" aria-modal="true" :aria-label="confirmState.message">
      <p class="message">{{ confirmState.message }}</p>
      <div class="buttons">
        <button ref="cancelButton" type="button" @click="answerConfirm(false)">やめる</button>
        <button
          type="button"
          :class="confirmState.danger ? 'danger' : 'primary'"
          @click="answerConfirm(true)"
        >
          {{ confirmState.okLabel }}
        </button>
      </div>
    </div>
  </div>
</template>

<style scoped>
.backdrop {
  position: fixed;
  inset: 0;
  z-index: 300;
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 16px;
  background: rgba(31, 41, 51, 0.45);
}

.dialog {
  width: min(400px, 100%);
  padding: 24px;
  border-radius: var(--radius);
  background: var(--color-surface);
  box-shadow: var(--shadow);
}

.message {
  margin: 0 0 24px;
  white-space: pre-line;
}

.buttons {
  display: flex;
  justify-content: flex-end;
  gap: 12px;
}
</style>
