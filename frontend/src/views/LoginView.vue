<script setup lang="ts">
// SC-16 ログイン（F-35、NF-15〜NF-17）
// モックでは、どのパスワードでも入れる。「ng」と入れたときだけ間違いとして数え、ロックの表示を試せる
import { computed, onBeforeUnmount, ref } from 'vue'
import { useRouter } from 'vue-router'
import { showToast } from '@/components/useToast'
import { preventImeEnter } from '@/utils/ime'

const router = useRouter()
const password = ref('')
const error = ref('')
const failedCount = ref(0)
const lockedUntil = ref<number | null>(null)
const now = ref(Date.now())
const timer = window.setInterval(() => (now.value = Date.now()), 1000)
onBeforeUnmount(() => window.clearInterval(timer))

const isLocked = computed(() => lockedUntil.value !== null && now.value < lockedUntil.value)

function login(): void {
  if (isLocked.value) return
  if (!password.value) {
    error.value = 'パスワードを入力してください'
    return
  }
  if (password.value === 'ng') {
    failedCount.value += 1
    password.value = ''
    // 5回続けて間違えたら、5分間ログインできない（NF-17：API-15 の 429）
    if (failedCount.value >= 5) {
      lockedUntil.value = Date.now() + 5 * 60 * 1000
      failedCount.value = 0
      error.value = '5分後にもう一度お試しください'
    } else {
      error.value = `パスワードが違います（あと${5 - failedCount.value}回まちがえると、5分間ログインできなくなります）`
    }
    return
  }
  error.value = ''
  failedCount.value = 0
  showToast('ログインしました')
  void router.push('/')
}
</script>

<template>
  <main class="login-page">
    <form
      class="card login-card"
      novalidate
      @submit.prevent="login"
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
      <button type="submit" class="primary login-button" :disabled="isLocked">ログイン</button>
      <p class="sub-text note">一度ログインすれば、この端末では30日間入り直さなくて済みます。</p>
      <p class="sub-text note mock-note">
        モックなので、どのパスワードでも入れます。「ng」と入れると間違いとして数え、5回で「5分後に〜」の表示を試せます。
      </p>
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

.mock-note {
  padding: 8px 12px;
  border-radius: var(--radius);
  background: var(--color-primary-light);
}
</style>
