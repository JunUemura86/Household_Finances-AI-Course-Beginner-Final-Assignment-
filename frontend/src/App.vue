<script setup lang="ts">
// 画面の枠：メニュー（PC は左、スマホは ≡ から開く）と中身（D-3 2）
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { NConfigProvider, dateJaJP, jaJP } from 'naive-ui'
import { themeOverrides } from '@/styles/theme'
import ConfirmDialog from '@/components/ConfirmDialog.vue'
import ToastMessage from '@/components/ToastMessage.vue'
import { showToast } from '@/components/useToast'
import { logout } from '@/api/session'

interface MenuItem {
  label: string
  to: string
  /** 今の住所が、このメニューの中の画面かどうか */
  match: (path: string) => boolean
}

const startsWithAny = (path: string, prefixes: string[]) =>
  prefixes.some((prefix) => path === prefix || path.startsWith(`${prefix}/`))

const menuItems: MenuItem[] = [
  { label: 'ホーム', to: '/', match: (p) => p === '/' },
  {
    label: '家計簿',
    to: '/transactions',
    match: (p) => startsWithAny(p, ['/transactions', '/reports', '/budgets', '/recurrings']),
  },
  { label: '資産', to: '/assets', match: (p) => startsWithAny(p, ['/assets']) },
  { label: '保険', to: '/insurances', match: (p) => startsWithAny(p, ['/insurances']) },
  { label: 'ローン', to: '/loans', match: (p) => startsWithAny(p, ['/loans']) },
  { label: '設定', to: '/settings/accounts', match: (p) => startsWithAny(p, ['/settings']) },
]

const route = useRoute()
const router = useRouter()
const menuOpen = ref(false)
const title = computed(() => route.meta.title ?? '家計簿')
const showLayout = computed(() => route.meta.layout !== 'none')

// 画面を移ったら、スマホのメニューを閉じる
watch(
  () => route.fullPath,
  () => {
    menuOpen.value = false
  },
)

// API-16：サーバーにログアウトを伝えてから、ログイン画面に移る
async function onLogout(): Promise<void> {
  try {
    await logout()
  } catch {
    // サーバーに届かなくても、画面の上ではログアウトした状態にしてログイン画面に移る
  }
  await router.push('/login')
  showToast('ログアウトしました')
}
</script>

<template>
  <!-- Naive UI の部品に、色（テーマ）と日本語の設定をまとめて渡す（D-1） -->
  <NConfigProvider :theme-overrides="themeOverrides" :locale="jaJP" :date-locale="dateJaJP">
    <div v-if="showLayout" class="layout">
      <header class="mobile-header">
        <span class="mobile-title">{{ title }}</span>
        <button
          type="button"
          class="menu-button"
          aria-label="メニューを開く"
          :aria-expanded="menuOpen"
          @click="menuOpen = true"
        >
          ≡
        </button>
      </header>

      <div v-if="menuOpen" class="menu-backdrop" @click="menuOpen = false" />

      <nav class="side-menu" :class="{ open: menuOpen }" aria-label="メニュー">
        <div class="menu-top">
          <span class="app-name">家計簿</span>
          <button
            type="button"
            class="menu-close"
            aria-label="メニューを閉じる"
            @click="menuOpen = false"
          >
            ✕
          </button>
        </div>
        <RouterLink
          v-for="item in menuItems"
          :key="item.to"
          :to="item.to"
          class="menu-link"
          :class="{ active: item.match(route.path) }"
          :aria-current="item.match(route.path) ? 'page' : undefined"
        >
          {{ item.label }}
        </RouterLink>
        <button type="button" class="logout" @click="onLogout">ログアウト</button>
      </nav>

      <main class="content">
        <h1 class="page-title">{{ title }}</h1>
        <!-- 住所が変わったら画面を作り直す（同じ画面を「登録」と「詳細」で使い回すため） -->
        <RouterView :key="route.path" />
      </main>
    </div>

    <RouterView v-else />

    <ConfirmDialog />
    <ToastMessage />
  </NConfigProvider>
</template>

<style scoped>
/* ---- スマホ（幅 768px 未満） ---- */
.mobile-header {
  position: sticky;
  top: 0;
  z-index: 50;
  display: flex;
  align-items: center;
  justify-content: space-between;
  height: 56px;
  padding: 0 8px 0 16px;
  background: var(--color-primary);
  color: #fff;
}

.mobile-title {
  font-weight: 700;
}

.menu-button {
  width: 44px;
  padding: 0;
  border: none;
  background: none;
  color: #fff;
  font-size: 26px;
}

.menu-backdrop {
  position: fixed;
  inset: 0;
  z-index: 90;
  background: rgba(31, 41, 51, 0.45);
}

.side-menu {
  position: fixed;
  top: 0;
  right: 0;
  bottom: 0;
  z-index: 100;
  display: flex;
  flex-direction: column;
  width: 240px;
  padding: 8px 0 16px;
  background: var(--color-surface);
  box-shadow: var(--shadow);
  transform: translateX(100%);
  transition: transform 0.2s;
}

.side-menu.open {
  transform: translateX(0);
}

.menu-top {
  display: flex;
  align-items: center;
  justify-content: space-between;
  padding: 0 8px 8px 16px;
}

.app-name {
  font-weight: 700;
  color: var(--color-primary);
}

.menu-close {
  width: 44px;
  padding: 0;
  border: none;
  background: none;
  font-size: 18px;
}

.menu-link {
  display: flex;
  align-items: center;
  min-height: 48px;
  padding: 0 20px;
  color: var(--color-text);
  text-decoration: none;
}

.menu-link.active {
  background: var(--color-primary-light);
  color: var(--color-primary);
  font-weight: 700;
  box-shadow: inset 4px 0 0 var(--color-primary);
}

.logout {
  margin: auto 16px 0;
}

.content {
  padding: 16px;
  /* スマホでは、ページのいちばん下まで来ると Chrome などのバー（タブ・アドレス）が画面の下に出て、
     いちばん下のボタン（予算の保存など）が隠れたまま押せなくなる。ボタンをバーより上まで
     スクロールできるよう、下に大きめの余白を取る（iPhone の画面下の部分の分も足す） */
  padding-bottom: calc(120px + env(safe-area-inset-bottom));
  max-width: 960px;
}

.page-title {
  display: none;
}

/* ---- PC（幅 768px 以上）：メニューを左に常に出す ---- */
@media (min-width: 768px) {
  .content {
    padding-bottom: 16px;
  }

  .layout {
    display: flex;
    min-height: 100vh;
  }

  .mobile-header,
  .menu-backdrop,
  .menu-close {
    display: none;
  }

  .side-menu {
    position: sticky;
    top: 0;
    left: 0;
    height: 100vh;
    width: var(--menu-width);
    flex-shrink: 0;
    border-right: 1px solid var(--color-border);
    box-shadow: none;
    transform: none;
    transition: none;
  }

  .menu-top {
    padding: 16px 20px;
  }

  .app-name {
    font-size: 20px;
  }

  .content {
    flex: 1;
    padding: 24px 32px;
  }

  .page-title {
    display: block;
    margin: 0 0 16px;
    font-size: 24px;
  }
}
</style>
