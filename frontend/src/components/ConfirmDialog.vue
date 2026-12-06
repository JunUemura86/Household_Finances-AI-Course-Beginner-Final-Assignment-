<script setup lang="ts">
// 確認画面（D-3 3、NF-14）。重ねる仕組みとボタンは Naive UI を使う（D-3 4）
// 枠の外を押す・Esc を押すと「やめる」と同じ扱いにする
// 開いたときは、うっかり消さないよう「やめる」にフォーカスを当てる（最初のボタンに自動で当たる）
import { NButton, NModal } from 'naive-ui'
import AppIcon from './AppIcon.vue'
import { answerConfirm, confirmState } from './useConfirm'

function onUpdateShow(show: boolean): void {
  if (!show) answerConfirm(false)
}
</script>

<template>
  <NModal :show="confirmState.open" @update:show="onUpdateShow">
    <div class="dialog" role="alertdialog" aria-modal="true" :aria-label="confirmState.message">
      <span class="mark" :class="{ danger: confirmState.danger }" aria-hidden="true">
        <AppIcon :name="confirmState.danger ? 'alert' : 'question'" :size="24" />
      </span>
      <p class="message">{{ confirmState.message }}</p>
      <div class="buttons">
        <NButton class="dialog-button" @click="answerConfirm(false)">やめる</NButton>
        <NButton
          class="dialog-button"
          :type="confirmState.danger ? 'error' : 'primary'"
          @click="answerConfirm(true)"
        >
          {{ confirmState.okLabel }}
        </NButton>
      </div>
    </div>
  </NModal>
</template>

<style scoped>
.dialog {
  width: min(400px, calc(100vw - 32px));
  padding: 24px;
  border-radius: 16px;
  background: var(--color-surface);
  box-shadow:
    0 12px 32px rgba(16, 24, 40, 0.18),
    0 2px 6px rgba(16, 24, 40, 0.08);
}

.mark {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 44px;
  height: 44px;
  margin-bottom: 12px;
  border-radius: 50%;
  background: var(--color-primary-light);
  color: var(--color-primary);
}

.mark.danger {
  background: #fdecec;
  color: var(--color-danger);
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

/* 指で押しやすい高さにする（NF-02） */
.dialog-button {
  height: 44px;
  min-width: 96px;
}
</style>
