<script setup lang="ts">
// 画面の枠：メニュー（PC は左、スマホは ≡ から開く）と中身（D-3 2）
// メニューは濃い紺色で、各項目にアイコンを付ける（D-3 4）
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { NConfigProvider, dateJaJP, jaJP } from 'naive-ui'
import { themeOverrides } from '@/styles/theme'
import AppIcon, { type IconName } from '@/components/AppIcon.vue'
import ConfirmDialog from '@/components/ConfirmDialog.vue'
import ToastMessage from '@/components/ToastMessage.vue'
import { showToast } from '@/components/useToast'
import { logout } from '@/api/session'

interface MenuItem {
  label: string
  to: string
  icon: IconName
  /** 今の住所が、このメニューの中の画面かどうか */
  match: (path: string) => boolean
}

const startsWithAny = (path: string, prefixes: string[]) =>
  prefixes.some((prefix) => path === prefix || path.startsWith(`${prefix}/`))

const menuItems: MenuItem[] = [
  { label: 'ホーム', to: '/', icon: 'home', match: (p) => p === '/' },
  {
    label: '家計簿',
    to: '/transactions',
    icon: 'book',
    match: (p) => startsWithAny(p, ['/transactions', '/reports', '/budgets', '/recurrings']),
  },
  { label: '資産', to: '/assets', icon: 'bank', match: (p) => startsWithAny(p, ['/assets']) },
  {
    label: '保険',
    to: '/insurances',
    icon: 'shield',
    match: (p) => startsWithAny(p, ['/insurances']),
  },
  { label: 'ローン', to: '/loans', icon: 'house', match: (p) => startsWithAny(p, ['/loans']) },
  {
    label: '設定',
    to: '/settings/accounts',
    icon: 'settings',
    match: (p) => startsWithAny(p, ['/settings']),
  },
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
        <span class="brand-mark small" aria-hidden="true">¥</span>
        <span class="mobile-title">{{ title }}</span>
        <button
          type="button"
          class="icon-button"
          aria-label="メニューを開く"
          :aria-expanded="menuOpen"
          @click="menuOpen = true"
        >
          <AppIcon name="menu" :size="24" />
        </button>
      </header>

      <Transition name="fade">
        <div v-if="menuOpen" class="menu-backdrop" @click="menuOpen = false" />
      </Transition>

      <nav class="side-menu" :class="{ open: menuOpen }" aria-label="メニュー">
        <div class="menu-top">
          <span class="brand-mark" aria-hidden="true">¥</span>
          <span class="brand">
            <span class="app-name">家計簿</span>
            <span class="app-sub">わが家のお金</span>
          </span>
          <button
            type="button"
            class="icon-button menu-close"
            aria-label="メニューを閉じる"
            @click="menuOpen = false"
          >
            <AppIcon name="close" />
          </button>
        </div>

        <div class="menu-links">
          <RouterLink
            v-for="item in menuItems"
            :key="item.to"
            :to="item.to"
            class="menu-link"
            :class="{ active: item.match(route.path) }"
            :aria-current="item.match(route.path) ? 'page' : undefined"
          >
            <AppIcon :name="item.icon" />
            <span>{{ item.label }}</span>
          </RouterLink>
        </div>

        <button type="button" class="menu-link logout" @click="onLogout">
          <AppIcon name="logout" />
          <span>ログアウト</span>
        </button>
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
/* メニューの濃い紺色。ホームの青い帯（#2f5d8a）と同じ系統の色にする */
.layout {
  --menu-bg: linear-gradient(180deg, #14243a 0%, #1b3150 100%);
  --menu-text: rgba(255, 255, 255, 0.72);
}

/* ---- スマホ（幅 768px 未満） ---- */
.mobile-header {
  position: sticky;
  top: 0;
  z-index: 50;
  display: flex;
  align-items: center;
  gap: 10px;
  height: 56px;
  padding: 0 4px 0 16px;
  background: #14243a;
  color: #fff;
  box-shadow: 0 2px 8px rgba(16, 24, 40, 0.18);
}

.mobile-title {
  flex: 1;
  font-weight: 700;
}

.icon-button {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  width: 44px;
  padding: 0;
  border: none;
  border-radius: 10px;
  background: none;
  color: inherit;
}

.icon-button:hover {
  background: rgba(255, 255, 255, 0.08);
}

/* ロゴの代わりの、角の丸い四角に「¥」 */
.brand-mark {
  display: inline-flex;
  flex: none;
  align-items: center;
  justify-content: center;
  width: 36px;
  height: 36px;
  border-radius: 10px;
  background: linear-gradient(135deg, #4f86bd 0%, #2f5d8a 100%);
  color: #fff;
  font-weight: 700;
  box-shadow: 0 2px 6px rgba(0, 0, 0, 0.25);
}

.brand-mark.small {
  width: 30px;
  height: 30px;
  border-radius: 8px;
  font-size: 14px;
}

.menu-backdrop {
  position: fixed;
  inset: 0;
  z-index: 90;
  background: rgba(16, 24, 40, 0.5);
}

.side-menu {
  position: fixed;
  top: 0;
  right: 0;
  bottom: 0;
  z-index: 100;
  display: flex;
  flex-direction: column;
  width: 260px;
  padding: 12px 12px calc(16px + env(safe-area-inset-bottom));
  background: var(--menu-bg);
  color: #fff;
  box-shadow: -8px 0 24px rgba(0, 0, 0, 0.25);
  transform: translateX(100%);
  transition: transform 0.22s ease;
}

.side-menu.open {
  transform: translateX(0);
}

.menu-top {
  display: flex;
  align-items: center;
  gap: 12px;
  padding: 4px 4px 20px 8px;
  margin-bottom: 8px;
  border-bottom: 1px solid rgba(255, 255, 255, 0.08);
}

.brand {
  display: flex;
  flex: 1;
  flex-direction: column;
  line-height: 1.3;
}

.app-name {
  font-size: 18px;
  font-weight: 700;
}

.app-sub {
  color: rgba(255, 255, 255, 0.55);
  font-size: 12px;
}

.menu-links {
  display: flex;
  flex-direction: column;
  gap: 4px;
}

.menu-link {
  position: relative;
  display: flex;
  align-items: center;
  gap: 12px;
  width: 100%;
  min-height: 46px;
  padding: 0 14px;
  border: none;
  border-radius: 10px;
  background: none;
  color: var(--menu-text);
  font-size: 15px;
  text-decoration: none;
  transition:
    background 0.15s,
    color 0.15s;
}

.menu-link:hover {
  background: rgba(255, 255, 255, 0.06);
  color: #fff;
}

/* 選んでいる項目：少し明るい帯＋左に水色の線 */
.menu-link.active {
  background: rgba(255, 255, 255, 0.12);
  color: #fff;
  font-weight: 700;
}

.menu-link.active::before {
  content: '';
  position: absolute;
  top: 10px;
  bottom: 10px;
  left: 0;
  width: 3px;
  border-radius: 0 3px 3px 0;
  background: #7fb2e5;
}

.logout {
  margin-top: auto;
}

.content {
  padding: 16px;
  /* スマホでは、ページのいちばん下まで来ると Chrome などのバー（タブ・アドレス）が画面の下に出て、
     いちばん下のボタン（予算の保存など）が隠れたまま押せなくなる。ボタンをバーより上まで
     スクロールできるよう、下に大きめの余白を取る（iPhone の画面下の部分の分も足す） */
  padding-bottom: calc(120px + env(safe-area-inset-bottom));
  max-width: 1200px;
}

.page-title {
  display: none;
}

.fade-enter-active,
.fade-leave-active {
  transition: opacity 0.2s;
}

.fade-enter-from,
.fade-leave-to {
  opacity: 0;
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
    padding: 20px 12px;
    box-shadow: none;
    transform: none;
    transition: none;
  }

  .content {
    flex: 1;
    min-width: 0;
    padding: 28px 32px;
  }

  .page-title {
    display: block;
    margin: 0 0 20px;
    font-size: 24px;
    font-weight: 700;
    letter-spacing: 0.02em;
  }
}
</style>
