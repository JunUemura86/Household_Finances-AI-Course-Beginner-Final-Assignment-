<script setup lang="ts">
// 用語の説明ボタン（ⓘ）（F-36、D-3 3）
// 開く位置の計算と閉じ方は自分で書き、見た目は Naive UI のボタンとアイコンで整える（D-3 4）
import { computed, nextTick, onBeforeUnmount, ref } from 'vue'
import { NButton } from 'naive-ui'
import { glossary, type GlossaryKey } from '@/glossary/terms'
import AppIcon from './AppIcon.vue'
import { copyText } from '@/utils/clipboard'
import { showToast } from './useToast'

const props = defineProps<{ term: GlossaryKey }>()

const entry = computed(() => glossary[props.term])
const open = ref(false)
const button = ref<HTMLButtonElement | null>(null)
const panel = ref<HTMLDivElement | null>(null)
const position = ref({ top: 0, left: 0, width: 320 })

const MARGIN = 16

/** 説明の枠を、ボタンのすぐ近くで、画面からはみ出さない位置に置く */
async function place(): Promise<void> {
  if (!button.value) return
  const rect = button.value.getBoundingClientRect()
  const width = Math.min(320, window.innerWidth - MARGIN * 2)
  const left = Math.min(Math.max(rect.left - 8, MARGIN), window.innerWidth - width - MARGIN)
  position.value = { top: rect.bottom + 8, left, width }
  await nextTick()
  // 下に入りきらなければ、ボタンの上に出す
  const height = panel.value?.offsetHeight ?? 0
  if (rect.bottom + 8 + height > window.innerHeight - MARGIN) {
    position.value.top = Math.max(MARGIN, rect.top - 8 - height)
  }
}

async function show(): Promise<void> {
  open.value = true
  await place()
  document.addEventListener('pointerdown', onOutside, true)
  document.addEventListener('keydown', onKeydown)
  window.addEventListener('resize', close)
  window.addEventListener('scroll', close, true)
}

function close(): void {
  open.value = false
  document.removeEventListener('pointerdown', onOutside, true)
  document.removeEventListener('keydown', onKeydown)
  window.removeEventListener('resize', close)
  window.removeEventListener('scroll', close, true)
}

function toggle(): void {
  if (open.value) close()
  else void show()
}

/** 枠の外を押したら閉じる */
function onOutside(event: PointerEvent): void {
  const target = event.target as Node
  if (panel.value?.contains(target) || button.value?.contains(target)) return
  close()
}

function onKeydown(event: KeyboardEvent): void {
  if (event.key === 'Escape') {
    close()
    button.value?.focus()
  }
}

/** 質問文をコピーしてから、Claude を新しいタブで開く */
function askClaude(): void {
  const question = `「${entry.value.title}」とは何ですか。超初心者にも分かりやすく、例を使って教えてください。`
  copyText(question)
  window.open(`https://claude.ai/new?q=${encodeURIComponent(question)}`, '_blank', 'noopener')
  showToast('質問文をコピーしました')
}

onBeforeUnmount(close)
</script>

<template>
  <button
    ref="button"
    type="button"
    class="help-button"
    :aria-label="`「${entry.title}」の説明`"
    :aria-expanded="open"
    @click="toggle"
  >
    i
  </button>
  <Teleport to="body">
    <div
      v-if="open"
      ref="panel"
      class="help-panel"
      role="dialog"
      :aria-label="entry.title"
      :style="{
        top: `${position.top}px`,
        left: `${position.left}px`,
        width: `${position.width}px`,
      }"
    >
      <div class="help-header">
        <span class="help-mark" aria-hidden="true"><AppIcon name="question" :size="18" /></span>
        <span class="help-title">{{ entry.title }}</span>
        <button type="button" class="close-button" aria-label="閉じる" @click="close">
          <AppIcon name="close" :size="18" />
        </button>
      </div>
      <p v-for="(paragraph, index) in entry.body" :key="index" class="help-body">
        {{ paragraph }}
      </p>
      <div class="help-footer">
        <NButton class="claude-button" type="primary" secondary @click="askClaude">
          Claude に聞く ↗
        </NButton>
      </div>
    </div>
  </Teleport>
</template>

<style scoped>
/* 見た目は小さな丸い「i」。押せる範囲は 44px 確保する（NF-02） */
.help-button {
  position: relative;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 20px;
  min-height: 20px;
  height: 20px;
  margin: 0 4px;
  padding: 0;
  border: none;
  border-radius: 50%;
  background: var(--color-primary-light);
  color: var(--color-primary);
  font-family: Georgia, 'Times New Roman', serif;
  font-size: 12px;
  font-style: italic;
  font-weight: 700;
  line-height: 1;
  vertical-align: middle;
  transition:
    background 0.15s,
    color 0.15s;
}

.help-button::after {
  content: '';
  position: absolute;
  inset: -12px;
}

.help-button:hover,
.help-button[aria-expanded='true'] {
  background: var(--color-primary);
  color: #fff;
}

.help-panel {
  position: fixed;
  z-index: 3000; /* 入力の枠（Naive UI の NModal）の中で開いても、枠より前に出す */
  padding: 14px 16px 16px;
  border: 1px solid #e6eaf0;
  border-radius: 14px;
  background: var(--color-surface);
  box-shadow:
    0 12px 32px rgba(16, 24, 40, 0.16),
    0 2px 6px rgba(16, 24, 40, 0.06);
  animation: pop 0.15s ease-out;
}

@keyframes pop {
  from {
    opacity: 0;
    transform: translateY(-4px);
  }
}

.help-header {
  display: flex;
  align-items: center;
  gap: 10px;
  padding-bottom: 10px;
  border-bottom: 1px solid #eef1f5;
}

.help-mark {
  display: inline-flex;
  flex: none;
  align-items: center;
  justify-content: center;
  width: 30px;
  height: 30px;
  border-radius: 8px;
  background: var(--color-primary-light);
  color: var(--color-primary);
}

.help-title {
  flex: 1;
  font-weight: 700;
}

.close-button {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  min-height: 36px;
  width: 36px;
  padding: 0;
  border: none;
  border-radius: 8px;
  background: none;
  color: var(--color-sub);
}

.close-button:hover {
  background: #f1f4f8;
  color: var(--color-text);
}

.help-body {
  margin: 10px 0;
  color: #334155;
  font-size: 15px;
  line-height: 1.7;
}

.help-footer {
  display: flex;
  justify-content: flex-end;
  padding-top: 4px;
}
</style>
