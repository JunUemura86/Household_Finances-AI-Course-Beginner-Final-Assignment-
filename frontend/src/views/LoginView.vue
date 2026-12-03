<script setup lang="ts">
// SC-16 ログイン（F-35、NF-15〜NF-17、D-4 3-1）
// パスワードはサーバーが確かめる。間違い（422）・ロック中（429）のメッセージは、サーバーから届いたものを出す
import { computed, onBeforeUnmount, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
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
    <form
      class="card login-card"
      novalidate
      @submit.prevent="submit"
      @keydown.enter="preventImeEnter"
    >
      <h1 class="app-name">家計簿</h1>
      <div class="field">
        <label for="login-password">パスワード</label>
        <input
          id="login-password"
          v-model="password"
          type="password"
          autocomplete="current-password"
          :disabled="isLocked"
        />
        <span v-if="error" class="field-error" role="alert">{{ error }}</span>
      </div>
      <button type="submit" class="primary login-button" :disabled="isLocked || sending">
        ログイン
      </button>
      <p class="sub-text note">一度ログインすれば、この端末では30日間入り直さなくて済みます。</p>
    </form>
  </main>
</template>

<style scoped>
.login-page {
  display: flex;
  align-items: center;
  justify-content: center;
  min-height: 100vh;
  padding: 16px;
}

.login-card {
  width: min(360px, 100%);
  padding: 32px 24px;
}

.app-name {
  margin: 0 0 24px;
  color: var(--color-primary);
  font-size: 28px;
  text-align: center;
}

.login-button {
  width: 100%;
}

.note {
  margin: 16px 0 0;
}
</style>
