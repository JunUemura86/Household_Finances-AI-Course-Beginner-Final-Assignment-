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

router.afterEach((to) => {
  document.title = `${to.meta.title} | 家計簿`
})
