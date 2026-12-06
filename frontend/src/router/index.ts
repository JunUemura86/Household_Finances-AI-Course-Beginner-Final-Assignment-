// メニューと画面の切り替え（D-3 1、D-7 2-4）
import { createRouter, createWebHistory } from 'vue-router'
// 最初に開くホームとログインだけは、はじめから読み込んでおく
import HomeView from '@/views/HomeView.vue'
import LoginView from '@/views/LoginView.vue'
import { onUnauthorized } from '@/api/client'
import { fetchSession, markLoggedOut, sessionState } from '@/api/session'
import { safeRedirect } from '@/utils/redirect'

// ほかの画面は、初めて開いたときに読み込む（分割読み込み：D-7 1-4）
// メニューのまとまりごとに1つのファイルにする（webpackChunkName）。同じまとまりの中ならタブを切り替えても待たない
const TransactionListView = () =>
  import(/* webpackChunkName: "kakeibo" */ '@/views/TransactionListView.vue')
const CsvImportView = () => import(/* webpackChunkName: "kakeibo" */ '@/views/CsvImportView.vue')
const ReportView = () => import(/* webpackChunkName: "kakeibo" */ '@/views/ReportView.vue')
const BudgetView = () => import(/* webpackChunkName: "kakeibo" */ '@/views/BudgetView.vue')
const RecurringListView = () =>
  import(/* webpackChunkName: "kakeibo" */ '@/views/RecurringListView.vue')
const AssetView = () => import(/* webpackChunkName: "assets" */ '@/views/AssetView.vue')
const InsuranceListView = () =>
  import(/* webpackChunkName: "insurance" */ '@/views/InsuranceListView.vue')
const InsuranceDetailView = () =>
  import(/* webpackChunkName: "insurance" */ '@/views/InsuranceDetailView.vue')
const LoanListView = () => import(/* webpackChunkName: "loans" */ '@/views/LoanListView.vue')
const LoanDetailView = () => import(/* webpackChunkName: "loans" */ '@/views/LoanDetailView.vue')
const LoanSimulationView = () =>
  import(/* webpackChunkName: "loans" */ '@/views/LoanSimulationView.vue')
const AccountSettingsView = () =>
  import(/* webpackChunkName: "settings" */ '@/views/AccountSettingsView.vue')
const OptionSettingsView = () =>
  import(/* webpackChunkName: "settings" */ '@/views/OptionSettingsView.vue')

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

// 画面のファイルを読み込めなかったとき（D-7 1-4）
// 画面を開いたままの間に新しい build をすると、古い画面のファイルが消えて、まだ開いていない画面を読み込めなくなる。
// そのときは、開こうとした画面の住所でページを1回だけ読み込み直し、新しいファイルを使う。
// 何度も読み込み直さないよう、読み込み直したことをこのタブの中だけ覚えておく（sessionStorage）
const RELOADED_KEY = 'reloadedForChunk'

const isChunkLoadError = (error: unknown) =>
  error instanceof Error &&
  (error.name === 'ChunkLoadError' || /Loading (CSS )?chunk .+ failed/.test(error.message))

router.onError((error, to) => {
  if (!isChunkLoadError(error) || sessionStorage.getItem(RELOADED_KEY)) return
  sessionStorage.setItem(RELOADED_KEY, '1')
  window.location.assign(to.fullPath)
})

router.afterEach((to) => {
  document.title = `${to.meta.title} | 家計簿`
  // 画面を開けたら、次にファイルが消えたときにまた1回読み込み直せるようにする
  sessionStorage.removeItem(RELOADED_KEY)
})
