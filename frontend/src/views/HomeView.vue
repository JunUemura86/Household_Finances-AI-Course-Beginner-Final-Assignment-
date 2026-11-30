<script setup lang="ts">
// SC-01 ホーム
// モックの1回目では、共通の部品の見本を表示する（2回目でホームの中身に置き換える）
import HelpButton from '@/components/HelpButton.vue'
import { confirmDialog } from '@/components/useConfirm'
import { showToast } from '@/components/useToast'
import { glossary, type GlossaryKey } from '@/glossary/terms'
import { formatYen } from '@/utils/format'

const loanTerms: GlossaryKey[] = [
  'equal_payment',
  'equal_principal',
  'fixed_rate',
  'variable_rate',
  'five_year_rule',
  'rule_125',
  'unpaid_interest',
  'principal',
  'interest',
  'base_month',
  'bonus_repayment',
  'override',
  'prepayment',
  'shorten',
  'reduce',
  'payoff_month',
]
const insuranceTerms: GlossaryKey[] = [
  'contractor',
  'insured',
  'beneficiary',
  'renewal_date',
  'maturity_date',
  'coverage_period',
]

async function tryDelete(): Promise<void> {
  const ok = await confirmDialog('この収支を消しますか？\n消すと元に戻せません。', {
    okLabel: '消す',
    danger: true,
  })
  showToast(ok ? '消しました（モックなので実際には消えません）' : 'やめました')
}
</script>

<template>
  <div class="card notice">
    ホームの中身は、モックの2回目で作ります。今は、全画面で共通の部品の見本を表示しています。
  </div>

  <section class="card section">
    <h2>確認画面と完了のお知らせ</h2>
    <p class="sub-text">
      削除の前などに、アプリの中で確認画面を出します（ブラウザの確認は使いません）。
    </p>
    <div class="row">
      <button type="button" class="danger" @click="tryDelete">削除してみる</button>
      <button type="button" @click="showToast('保存しました')">保存してみる</button>
    </div>
  </section>

  <section class="card section">
    <h2>金額の表示</h2>
    <p>
      支出 {{ formatYen(5000) }}／収入 <span class="income">+{{ formatYen(300000) }}</span
      >／超過
      <span class="danger-text">{{ formatYen(-1000) }}</span>
    </p>
  </section>

  <section class="card section">
    <h2>用語の説明ボタン（ⓘ）</h2>
    <p class="sub-text">
      ⓘ を押すと説明が出ます。✕ か、枠の外を押すと閉じます。「Claude
      に聞く」で、質問文をコピーしてから Claude を開きます。
    </p>
    <h3>ローン</h3>
    <ul class="term-list">
      <li v-for="term in loanTerms" :key="term">
        {{ glossary[term].title }}<HelpButton :term="term" />
      </li>
    </ul>
    <h3>保険</h3>
    <ul class="term-list">
      <li v-for="term in insuranceTerms" :key="term">
        {{ glossary[term].title }}<HelpButton :term="term" />
      </li>
    </ul>
  </section>
</template>

<style scoped>
.notice {
  margin-bottom: 16px;
  background: var(--color-primary-light);
  border-color: var(--color-primary-light);
}

.section {
  margin-bottom: 16px;
}

.section h2 {
  margin: 0 0 8px;
  font-size: 18px;
}

.section h3 {
  margin: 16px 0 8px;
  font-size: 16px;
}

.row {
  display: flex;
  flex-wrap: wrap;
  gap: 12px;
}

.term-list {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(150px, 1fr));
  gap: 4px 16px;
  margin: 0;
  padding: 0;
  list-style: none;
}

.term-list li {
  display: flex;
  align-items: center;
  min-height: 44px;
}
</style>
