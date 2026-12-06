<script setup lang="ts">
// SC-16 ログイン（F-35、NF-15〜NF-17、D-4 3-1）
// パスワードはサーバーが確かめる。間違い（422）・ロック中（429）のメッセージは、サーバーから届いたものを出す
import { computed, onBeforeUnmount, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { NButton, NInput } from 'naive-ui'
import { showToast } from '@/components/useToast'
import { preventImeEnter } from '@/utils/ime'
import { ApiError } from '@/api/client'
import { login } from '@/api/session'
import { safeRedirect } from '@/utils/redirect'

const route = useRoute()
const router = useRouter()
const password = ref('')
const error = ref('')
const sending = ref(false)
const lockedUntil = ref<number | null>(null)
const now = ref(Date.now())
const timer = window.setInterval(() => (now.value = Date.now()), 1000)
onBeforeUnmount(() => window.clearInterval(timer))

// ロックが解ける時刻までは、ボタンを押せないようにする（NF-17）
const isLocked = computed(() => lockedUntil.value !== null && now.value < lockedUntil.value)

async function submit(): Promise<void> {
  if (isLocked.value || sending.value) return
  if (!password.value) {
    error.value = 'パスワードを入力してください'
    return
  }

  sending.value = true
  try {
    await login(password.value)
    error.value = ''
    showToast('ログインしました')
    // もともと開こうとしていた画面に戻る
    await router.replace(safeRedirect(route.query.redirect))
  } catch (e) {
    password.value = ''
    if (!(e instanceof ApiError)) throw e
    error.value = e.fieldMessages().password ?? e.message
    if (e.status === 429 && typeof e.body?.locked_until === 'string') {
      lockedUntil.value = Date.parse(e.body.locked_until)
    }
  } finally {
    sending.value = false
  }
}
</script>

<template>
  <main class="login-page">
    <form class="login-card" novalidate @submit.prevent="submit" @keydown.enter="preventImeEnter">
      <!-- メニューと同じロゴ（角の丸い四角に「¥」）とアプリ名 -->
      <div class="brand">
        <span class="brand-mark" aria-hidden="true">¥</span>
        <h1 class="app-name">家計簿</h1>
        <p class="app-sub">わが家のお金</p>
      </div>

      <div class="field">
        <label for="login-password">パスワード</label>
        <!-- 目のボタンを押すと、入力した文字を見られる（打ち間違いに気づけるように） -->
        <NInput
          v-model:value="password"
          type="password"
          show-password-on="click"
          size="large"
          :disabled="isLocked"
          :status="error ? 'error' : undefined"
          :input-props="{ id: 'login-password', autocomplete: 'current-password' }"
        />
        <span v-if="error" class="field-error" role="alert">{{ error }}</span>
      </div>
      <NButton
        type="primary"
        size="large"
        attr-type="submit"
        block
        class="login-button"
        :loading="sending"
        :disabled="isLocked || sending"
      >
        ログイン
      </NButton>
      <p class="note">一度ログインすれば、この端末では30日間入り直さなくて済みます。</p>
    </form>
  </main>
</template>

<style scoped>
/* 背景はメニューと同じ紺色のグラデーション */
.login-page {
  display: flex;
  align-items: center;
  justify-content: center;
  min-height: 100vh;
  min-height: 100dvh;
  padding: 16px;
  background:
    radial-gradient(circle at 20% 15%, rgba(79, 134, 189, 0.35) 0%, transparent 45%),
    linear-gradient(160deg, #14243a 0%, #1b3150 60%, #244a6e 100%);
}

.login-card {
  width: min(380px, 100%);
  padding: 36px 28px 28px;
  border-radius: 18px;
  background: #fff;
  box-shadow:
    0 20px 48px rgba(0, 0, 0, 0.3),
    0 4px 12px rgba(0, 0, 0, 0.15);
}

.brand {
  display: flex;
  flex-direction: column;
  align-items: center;
  margin-bottom: 28px;
}

/* メニューの「¥」と同じ形で、大きくしたもの */
.brand-mark {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 56px;
  height: 56px;
  margin-bottom: 12px;
  border-radius: 16px;
  background: linear-gradient(135deg, #4f86bd 0%, #2f5d8a 100%);
  color: #fff;
  font-size: 26px;
  font-weight: 700;
  box-shadow: 0 6px 16px rgba(47, 93, 138, 0.35);
}

.app-name {
  margin: 0;
  color: var(--color-text);
  font-size: 26px;
  font-weight: 700;
}

.app-sub {
  margin: 2px 0 0;
  color: var(--color-sub);
  font-size: 13px;
}

.login-button {
  margin-top: 8px;
}

.note {
  margin: 16px 0 0;
  color: var(--color-sub);
  font-size: 13px;
  text-align: center;
}
</style>
