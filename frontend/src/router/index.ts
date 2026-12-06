// メニューと画面の切り替え（D-3 1、D-7 2-4）
import { createRouter, createWebHistory } from 'vue-router'
import HomeView from '@/views/HomeView.vue'
import TransactionListView from '@/views/TransactionListView.vue'
import CsvImportView from '@/views/CsvImportView.vue'
import ReportView from '@/views/ReportView.vue'
import BudgetView from '@/views/BudgetView.vue'
import RecurringListView from '@/views/RecurringListView.vue'
import AssetView from '@/views/AssetView.vue'
import InsuranceListView from '@/views/InsuranceListView.vue'
import InsuranceDetailView from '@/views/InsuranceDetailView.vue'
import LoanListView from '@/views/LoanListView.vue'
import LoanDetailView from '@/views/LoanDetailView.vue'
import LoanSimulationView from '@/views/LoanSimulationView.vue'
import AccountSettingsView from '@/views/AccountSettingsView.vue'
import OptionSettingsView from '@/views/OptionSettingsView.vue'
import LoginView from '@/views/LoginView.vue'
import HomeNaiveMockView from '@/views/HomeNaiveMockView.vue'
import { onUnauthorized } from '@/api/client'
import { fetchSession, markLoggedOut, sessionState } from '@/api/session'
import { safeRedirect } from '@/utils/redirect'

declare module 'vue-router' {
  interface RouteMeta {
    title: string
    // ログイン画面だけは、メニューのない形で表示する
    layout?: 'none'
  }
}

export const router = createRouter({
  history: createWebHistory(),
  routes: [
    { path: '/', component: HomeView, meta: { title: 'ホーム' } },
    { path: '/transactions', component: TransactionListView, meta: { title: '収支一覧' } },
    { path: '/transactions/import', component: CsvImportView, meta: { title: 'CSV 取り込み' } },
    { path: '/reports', component: ReportView, meta: { title: 'レポート' } },
    { path: '/budgets', component: BudgetView, meta: { title: '予算' } },
    { path: '/recurrings', component: RecurringListView, meta: { title: '固定費' } },
    { path: '/assets', component: AssetView, meta: { title: '資産' } },
    { path: '/insurances', component: InsuranceListView, meta: { title: '保険' } },
    { path: '/insurances/new', component: InsuranceDetailView, meta: { title: '保険の登録' } },
    { path: '/insurances/:id', component: InsuranceDetailView, meta: { title: '保険の詳細' } },
    { path: '/loans', component: LoanListView, meta: { title: 'ローン' } },
    { path: '/loans/simulation', component: LoanSimulationView, meta: { title: '繰上返済の試算' } },
    { path: '/loans/new', component: LoanDetailView, meta: { title: 'ローンの登録' } },
    { path: '/loans/:id', component: LoanDetailView, meta: { title: 'ローンの詳細' } },
    {
      path: '/settings/accounts',
      component: AccountSettingsView,
      meta: { title: '口座・カードの管理' },
    },
    { path: '/settings/options', component: OptionSettingsView, meta: { title: '選択肢の管理' } },
    // 【モック・Issue #37】Naive UI 版のホーム。見比べ終わったら消す
    { path: '/mock/home', component: HomeNaiveMockView, meta: { title: 'ホーム（Naive UI 版）' } },
    { path: '/login', component: LoginView, meta: { title: 'ログイン', layout: 'none' } },
    { path: '/:pathMatch(.*)*', redirect: '/' },
  ],
})

// API が 401 を返したら（入館証の期限切れなど）、ログイン画面に移る（D-4 1-5）
onUnauthorized(() => {
  markLoggedOut()
  const current = router.currentRoute.value
  if (current.path !== '/login') {
    void router.push({ path: '/login', query: { redirect: current.fullPath } })
  }
})

// ログインしていなければ、どの画面を開いてもログイン画面を出す（D-3 1）
router.beforeEach(async (to) => {
  if (!sessionState.checked) {
    try {
      await fetchSession()
    } catch {
      // サーバーにつながらないときは、ログインしていないものとして扱う。次に画面を移るときに確かめ直す
    }
  }

  if (!sessionState.loggedIn && to.path !== '/login') {
    // ログインしたら、もともと開こうとしていた画面に戻れるようにする
    return { path: '/login', query: to.fullPath === '/' ? {} : { redirect: to.fullPath } }
  }
  if (sessionState.loggedIn && to.path === '/login') {
    return safeRedirect(to.query.redirect)
  }
  return true
})

router.afterEach((to) => {
  document.title = `${to.meta.title} | 家計簿`
})
