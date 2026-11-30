// メニューと画面の切り替え（D-3 1、D-7 2-4）
import { createRouter, createWebHistory } from 'vue-router'
import HomeView from '@/views/HomeView.vue'
import ComingSoonView from '@/views/ComingSoonView.vue'

declare module 'vue-router' {
  interface RouteMeta {
    title: string
    // モックで何回目に作る画面か（作り終えたら消す）
    round?: number
    // ログイン画面だけは、メニューのない形で表示する
    layout?: 'none'
  }
}

export const router = createRouter({
  history: createWebHistory(),
  routes: [
    { path: '/', component: HomeView, meta: { title: 'ホーム' } },
    { path: '/transactions', component: ComingSoonView, meta: { title: '収支一覧', round: 2 } },
    {
      path: '/transactions/import',
      component: ComingSoonView,
      meta: { title: 'CSV 取り込み', round: 2 },
    },
    { path: '/reports', component: ComingSoonView, meta: { title: 'レポート', round: 2 } },
    { path: '/budgets', component: ComingSoonView, meta: { title: '予算', round: 2 } },
    { path: '/recurrings', component: ComingSoonView, meta: { title: '固定費', round: 2 } },
    { path: '/assets', component: ComingSoonView, meta: { title: '資産', round: 3 } },
    { path: '/insurances', component: ComingSoonView, meta: { title: '保険', round: 3 } },
    { path: '/insurances/new', component: ComingSoonView, meta: { title: '保険の登録', round: 3 } },
    { path: '/insurances/:id', component: ComingSoonView, meta: { title: '保険の詳細', round: 3 } },
    { path: '/loans', component: ComingSoonView, meta: { title: 'ローン', round: 4 } },
    {
      path: '/loans/simulation',
      component: ComingSoonView,
      meta: { title: '繰上返済の試算', round: 4 },
    },
    { path: '/loans/new', component: ComingSoonView, meta: { title: 'ローンの登録', round: 4 } },
    { path: '/loans/:id', component: ComingSoonView, meta: { title: 'ローンの詳細', round: 4 } },
    {
      path: '/settings/accounts',
      component: ComingSoonView,
      meta: { title: '口座・カードの管理', round: 5 },
    },
    {
      path: '/settings/options',
      component: ComingSoonView,
      meta: { title: '選択肢の管理', round: 5 },
    },
    {
      path: '/login',
      component: ComingSoonView,
      meta: { title: 'ログイン', round: 5, layout: 'none' },
    },
    { path: '/:pathMatch(.*)*', redirect: '/' },
  ],
})

router.afterEach((to) => {
  document.title = `${to.meta.title} | 家計簿`
})
