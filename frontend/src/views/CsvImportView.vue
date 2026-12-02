<script setup lang="ts">
// SC-04 CSV 取り込み（F-01〜F-03、D-6 3）
// モックでは、どのファイルを選んでも同じ作り物の明細を表示する
import { computed, ref } from 'vue'
import { useRouter } from 'vue-router'
import { showToast } from '@/components/useToast'
import { filters } from '@/components/useFilters'
import { mockDb, nextId } from '@/mock/data'
import { activeCards, expenseCategories } from '@/mock/api'
import { addDays, monthOf, today } from '@/utils/date'
import { formatDate, formatYen } from '@/utils/format'

interface PreviewRow {
  date: string
  payee: string
  amount: number
  memo: string
  /** 振り分けルールで自動で選ばれた費目（0 は未分類） */
  auto_category_id: number
  category_id: number
  remember: boolean
}

const router = useRouter()
const step = ref<1 | 2>(1)
const cardId = ref(activeCards()[0]?.id ?? 0)
const fileName = ref('')
const rows = ref<PreviewRow[]>([])
const skippedCount = 3
const error = ref('')

function onFileChange(event: Event): void {
  const input = event.target as HTMLInputElement
  fileName.value = input.files?.[0]?.name ?? ''
}

const categoryIdOf = (name: string) => mockDb.categories.find((c) => c.name === name)?.id ?? 0

/** ① 読み込む（API-05 の代わり） */
function load(): void {
  const base = today()
  const sample: [number, string, number, string, string][] = [
    [-1, 'まるやまスーパー', 4280, '食費', ''],
    [-1, 'コンビニ青葉', 540, '食費', ''],
    [-2, 'ETCカード売上', 210, '交通費', '〇〇イリグチ △△リヨウキ'],
    [-3, 'ひかりドラッグ', 1680, '日用品', ''],
    [-3, 'はなまる花店', 2200, '', ''],
    [-4, 'もりの雑貨店', 3300, '', ''],
  ]
  rows.value = sample.map(([days, payee, amount, category, memo]) => {
    const id = category ? categoryIdOf(category) : 0
    return {
      date: addDays(base, days),
      payee,
      amount,
      memo,
      auto_category_id: id,
      category_id: id,
      remember: true,
    }
  })
  error.value = ''
  step.value = 2
}

const unclassified = computed(() => rows.value.filter((r) => r.category_id === 0).length)

/** ③ 取り込む（API-06 の代わり） */
function importRows(): void {
  if (unclassified.value > 0) {
    error.value = `未分類の明細が ${unclassified.value} 件あります。費目を選んでください。`
    return
  }
  for (const r of rows.value) {
    mockDb.transactions.push({
      id: nextId(mockDb.transactions),
      date: r.date,
      kind: 'expense',
      amount: r.amount,
      payee: r.payee,
      account_id: null,
      card_id: cardId.value,
      memo: r.memo,
      source: 'csv',
      items: [{ category_id: r.category_id, amount: null }],
    })
    // 「このお店は次から自動」：同じキーワードのルールがあれば書き換える（D-6 3-4）
    if (r.category_id !== r.auto_category_id && r.remember) {
      const rule = mockDb.categoryRules.find((x) => x.keyword === r.payee)
      if (rule) rule.category_id = r.category_id
      else
        mockDb.categoryRules.push({
          id: nextId(mockDb.categoryRules),
          keyword: r.payee,
          category_id: r.category_id,
        })
    }
  }
  filters.month = monthOf(today())
  showToast(`${rows.value.length}件を取り込みました`)
  void router.push('/transactions')
}
</script>

<template>
  <RouterLink to="/transactions" class="back-link">← 収支一覧へ戻る</RouterLink>

  <section v-if="step === 1" class="card">
    <h2 class="step-title">① カードとファイルを選ぶ</h2>
    <div class="field">
      <label for="csv-card">カード</label>
      <select id="csv-card" v-model.number="cardId">
        <option v-for="c in activeCards()" :key="c.id" :value="c.id">{{ c.label }}</option>
      </select>
    </div>
    <div class="field">
      <label for="csv-file">楽天カードの CSV ファイル</label>
      <input id="csv-file" type="file" accept=".csv" @change="onFileChange" />
      <span class="sub-text"
        >モックなので、どのファイルを選んでも同じ作り物の明細が表示されます。</span
      >
    </div>
    <div class="form-buttons">
      <span />
      <button type="button" class="primary" :disabled="!fileName" @click="load">読み込む</button>
    </div>
  </section>

  <section v-else class="card">
    <h2 class="step-title">② 内容を確認する</h2>
    <p class="counts">
      新しい明細 <strong>{{ rows.length }}件</strong>
      <span class="sub-text">／ 重複のため飛ばす {{ skippedCount }}件</span>
    </p>

    <ul class="preview">
      <li v-for="(r, index) in rows" :key="index" class="preview-row">
        <div class="preview-top">
          <span>{{ formatDate(r.date).slice(5) }} {{ r.payee }}</span>
          <strong>{{ formatYen(r.amount) }}</strong>
        </div>
        <span v-if="r.memo" class="sub-text">{{ r.memo }}</span>
        <select
          v-model.number="r.category_id"
          :class="{ unclassified: r.category_id === 0 }"
          :aria-label="`${r.payee}の費目`"
        >
          <option :value="0">未分類</option>
          <option v-for="c in expenseCategories()" :key="c.id" :value="c.id">{{ c.name }}</option>
        </select>
        <label v-if="r.category_id !== 0 && r.category_id !== r.auto_category_id" class="remember">
          <input v-model="r.remember" type="checkbox" /> このお店は次から自動でこの費目にする
        </label>
      </li>
    </ul>

    <p v-if="error" class="field-error">{{ error }}</p>
    <div class="form-buttons">
      <button type="button" @click="step = 1">やめる</button>
      <button type="button" class="primary" @click="importRows">取り込む</button>
    </div>
  </section>
</template>

<style scoped>
.back-link {
  display: inline-flex;
  align-items: center;
  min-height: 44px;
  margin-bottom: 8px;
}

.step-title {
  margin: 0 0 16px;
  font-size: 18px;
}

.counts {
  margin: 0 0 12px;
}

.preview {
  margin: 0;
  padding: 0;
  list-style: none;
}

.preview-row {
  display: flex;
  flex-direction: column;
  gap: 6px;
  padding: 12px 0;
  border-bottom: 1px solid var(--color-border);
}

.preview-top {
  display: flex;
  justify-content: space-between;
  gap: 8px;
}

select.unclassified {
  border-color: var(--color-danger);
  color: var(--color-danger);
}

.remember {
  display: flex;
  align-items: center;
  gap: 8px;
  font-size: 14px;
}

.remember input {
  min-height: auto;
  width: 20px;
  height: 20px;
}
</style>
