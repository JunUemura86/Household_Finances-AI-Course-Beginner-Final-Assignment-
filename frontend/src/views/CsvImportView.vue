<script setup lang="ts">
// SC-04 CSV 取り込み（F-01〜F-03、D-6 3）
// ① カードとファイルを選んで読み込む（API-05：保存しない）→ ② 費目を確かめる → ③ 取り込む（API-06）
import { computed, onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { showToast } from '@/components/useToast'
import { filters } from '@/components/useFilters'
import { asApiError } from '@/api/client'
import { importCsv, previewCsv, type CsvPreview } from '@/api/csvImports'
import { fetchCards, fetchCategories } from '@/api/settings'
import type { Card, Category } from '@/types/models'
import { monthOf } from '@/utils/date'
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
const errors = ref<Record<string, string>>({})
// 送っている途中は、ボタンを押せないようにする（二重に送らないため）
const sending = ref(false)

// ---- 選択肢の読み込み（使用中の楽天カード・支出の費目） ----
const cards = ref<Card[]>([])
const categories = ref<Category[]>([])
const cardId = ref(0)

onMounted(async () => {
  try {
    const [cardList, categoryList] = await Promise.all([fetchCards(), fetchCategories()])
    cards.value = cardList.filter((c) => c.company === 'rakuten')
    categories.value = categoryList.filter((c) => c.kind === 'expense')
    cardId.value = cards.value[0]?.id ?? 0
  } catch (e) {
    errors.value = { form: asApiError(e).message }
  }
})

/** サーバーのエラーを、項目ごとのメッセージにする（項目に結び付かないものは form） */
function toErrors(e: unknown): Record<string, string> {
  const result: Record<string, string> = {}
  for (const item of asApiError(e).errors) result[item.field ?? 'form'] ??= item.message
  return result
}

// ---- ① 読み込む ----
const file = ref<File | null>(null)
const preview = ref<CsvPreview | null>(null)
const rows = ref<PreviewRow[]>([])

function onFileChange(event: Event): void {
  const input = event.target as HTMLInputElement
  file.value = input.files?.[0] ?? null
}

async function load(): Promise<void> {
  if (!file.value) return
  sending.value = true
  try {
    const result = await previewCsv(cardId.value, file.value)
    preview.value = result
    rows.value = result.rows.map((r) => ({
      ...r,
      auto_category_id: r.category_id ?? 0,
      category_id: r.category_id ?? 0,
      // 「このお店は次から自動」は、最初からチェックを入れておく（D-3 SC-04）
      remember: true,
    }))
    errors.value = {}
    step.value = 2
  } catch (e) {
    errors.value = toErrors(e)
  } finally {
    sending.value = false
  }
}

// ---- ② 確かめる ----
const unclassified = computed(() => rows.value.filter((r) => r.category_id === 0).length)

/** 費目を選び直したときだけ「次から自動」を出す */
const canRemember = (r: PreviewRow) => r.category_id !== 0 && r.category_id !== r.auto_category_id

function cancel(): void {
  step.value = 1
  errors.value = {}
}

// ---- ③ 取り込む ----
async function importRows(): Promise<void> {
  const p = preview.value
  if (!p) return
  if (unclassified.value > 0) {
    errors.value = { rows: `未分類の明細が${unclassified.value}件あります。費目を選んでください` }
    return
  }
  sending.value = true
  try {
    const result = await importCsv(
      p.card_id,
      p.file_name,
      p.skipped_count,
      rows.value.map((r) => ({
        date: r.date,
        payee: r.payee,
        amount: r.amount,
        memo: r.memo,
        category_id: r.category_id,
        remember: canRemember(r) && r.remember,
      })),
    )
    // 取り込んだ明細のうち、一番新しい日付の月の収支一覧を開く（ほかの月の CSV でも、取り込んだものが見えるように）
    const latest = rows.value.reduce((max, r) => (r.date > max ? r.date : max), '')
    if (latest) filters.month = monthOf(latest)
    showToast(
      `${result.imported_count}件を取り込みました` +
        (result.skipped_count ? `（重複のため ${result.skipped_count}件を飛ばしました）` : ''),
    )
    await router.push('/transactions')
  } catch (e) {
    errors.value = toErrors(e)
  } finally {
    sending.value = false
  }
}
</script>

<template>
  <RouterLink to="/transactions" class="back-link">← 収支一覧へ戻る</RouterLink>

  <section v-if="step === 1" class="card">
    <h2 class="step-title">① カードとファイルを選ぶ</h2>
    <div class="field">
      <label for="csv-card">カード</label>
      <select id="csv-card" v-model.number="cardId">
        <option v-if="!cards.length" :value="0" disabled>使用中の楽天カードがありません</option>
        <option v-for="c in cards" :key="c.id" :value="c.id">{{ c.label }}</option>
      </select>
      <span v-if="errors.card_id" class="field-error">{{ errors.card_id }}</span>
      <span v-if="!cards.length" class="sub-text">
        設定の「口座・カード」で、楽天カードを登録してください。
      </span>
    </div>
    <div class="field">
      <label for="csv-file">楽天カードの CSV ファイル</label>
      <input id="csv-file" type="file" accept=".csv" @change="onFileChange" />
      <span v-if="errors.file" class="field-error">{{ errors.file }}</span>
    </div>
    <div class="form-buttons">
      <span />
      <button type="button" class="primary" :disabled="!file || !cardId || sending" @click="load">
        読み込む
      </button>
    </div>
    <p v-if="errors.form" class="field-error" role="alert">{{ errors.form }}</p>
  </section>

  <section v-else class="card">
    <h2 class="step-title">② 内容を確認する</h2>
    <p class="counts">
      新しい明細 <strong>{{ rows.length }}件</strong>
      <span class="sub-text">／ 重複のため飛ばす {{ preview?.skipped_count ?? 0 }}件</span>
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
          <option v-for="c in categories" :key="c.id" :value="c.id">{{ c.name }}</option>
        </select>
        <label v-if="canRemember(r)" class="remember">
          <input v-model="r.remember" type="checkbox" /> このお店は次から自動でこの費目にする
        </label>
      </li>
    </ul>

    <p v-if="errors.rows" class="field-error" role="alert">{{ errors.rows }}</p>
    <p v-if="errors.items" class="field-error" role="alert">{{ errors.items }}</p>
    <p v-if="errors.form" class="field-error" role="alert">{{ errors.form }}</p>
    <div class="form-buttons">
      <button type="button" :disabled="sending" @click="cancel">やめる</button>
      <button type="button" class="primary" :disabled="sending || !rows.length" @click="importRows">
        取り込む
      </button>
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
