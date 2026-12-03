<script setup lang="ts">
// SC-04 CSV 取り込み（F-01〜F-03、D-6 3）
// ① カードとファイルを選んで読み込む（API-05：保存しない）→ ② 費目を確かめる → ③ 取り込む（API-06）
import { computed, onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import BaseDialog from '@/components/BaseDialog.vue'
import { showToast } from '@/components/useToast'
import { filters } from '@/components/useFilters'
import { asApiError } from '@/api/client'
import { importCsv, previewCsv, type CsvPreview } from '@/api/csvImports'
import { createCategory, fetchCards, fetchCategories, renameCategory } from '@/api/settings'
import type { Card, Category } from '@/types/models'
import { monthOf } from '@/utils/date'
import { formatDate, formatYen } from '@/utils/format'
import { preventImeEnter } from '@/utils/ime'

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

// ---- 「次から自動」の食い違い ----
// 同じお店に、違う費目の「次から自動」が付いていたら、どれにするかをその場で選んでもらう

interface RememberConflict {
  payee: string
  choices: { category_id: number; name: string; count: number }[]
}

const categoryName = (id: number) => categories.value.find((c) => c.id === id)?.name ?? ''

const conflicts = computed<RememberConflict[]>(() => {
  const byPayee = new Map<string, Map<number, number>>()
  for (const r of rows.value) {
    if (!canRemember(r) || !r.remember) continue
    const counts = byPayee.get(r.payee) ?? new Map<number, number>()
    counts.set(r.category_id, (counts.get(r.category_id) ?? 0) + 1)
    byPayee.set(r.payee, counts)
  }
  return [...byPayee]
    .filter(([, counts]) => counts.size > 1)
    .map(([payee, counts]) => ({
      payee,
      choices: [...counts].map(([id, count]) => ({
        category_id: id,
        name: categoryName(id),
        count,
      })),
    }))
})

/**
 * どれを次から自動にするかを決める。選んだ費目の明細だけチェックを残し、ほかは外す。
 * categoryId が 0 なら「今回は覚えない」（全部外す）。今回の明細の費目は、それぞれ選んだまま
 */
function resolveConflict(payee: string, categoryId: number): void {
  for (const r of rows.value) {
    if (r.payee === payee && canRemember(r)) r.remember = r.category_id === categoryId
  }
  errors.value = {}
}

// ---- 費目を足す・名前を変える（確認画面の中で：段階4の API-31・API-32） ----

/** プルダウンの「＋ 新しい費目を追加」の値 */
const ADD_CATEGORY = -1

const editorOpen = ref(false)
const nameDialog = ref<{ id: number | null; row: PreviewRow | null } | null>(null)
const nameText = ref('')
const nameErrors = ref<Record<string, string>>({})

function openName(id: number | null, row: PreviewRow | null = null): void {
  nameText.value = id ? categoryName(id) : ''
  nameErrors.value = {}
  nameDialog.value = { id, row }
}

/** 明細の費目を選んだとき。「＋ 新しい費目を追加」なら、名前を入れる窓を開く */
function onCategoryChange(row: PreviewRow, event: Event): void {
  const select = event.target as HTMLSelectElement
  const value = Number(select.value)
  if (value === ADD_CATEGORY) {
    select.value = String(row.category_id) // 選んでいた費目に戻しておく
    openName(null, row)
    return
  }
  row.category_id = value
}

async function saveName(): Promise<void> {
  const d = nameDialog.value
  if (!d) return
  sending.value = true
  try {
    const saved = d.id
      ? await renameCategory(d.id, nameText.value)
      : await createCategory({ name: nameText.value, kind: 'expense' })
    categories.value = (await fetchCategories()).filter((c) => c.kind === 'expense')
    // 明細のプルダウンから足したときは、その明細に足した費目を選ぶ
    if (d.row) d.row.category_id = saved.id
    showToast('保存しました')
    nameDialog.value = null
  } catch (e) {
    nameErrors.value = toErrors(e)
  } finally {
    sending.value = false
  }
}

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
  if (conflicts.value.length > 0) {
    errors.value = {
      rows: '次から自動の費目が分かれているお店があります。どれにするか選んでください',
    }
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
    <div class="step-header">
      <h2 class="step-title">② 内容を確認する</h2>
      <button type="button" @click="editorOpen = true">費目を編集</button>
    </div>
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
          :value="r.category_id"
          :class="{ unclassified: r.category_id === 0 }"
          :aria-label="`${r.payee}の費目`"
          @change="onCategoryChange(r, $event)"
        >
          <option :value="0">未分類</option>
          <option v-for="c in categories" :key="c.id" :value="c.id">{{ c.name }}</option>
          <option :value="ADD_CATEGORY">＋ 新しい費目を追加</option>
        </select>
        <label v-if="canRemember(r)" class="remember">
          <input v-model="r.remember" type="checkbox" /> このお店は次から自動でこの費目にする
        </label>
      </li>
    </ul>

    <div v-for="c in conflicts" :key="c.payee" class="conflict" role="alert">
      <p class="conflict-title">次から自動の費目が分かれています</p>
      <p>{{ c.payee }}：{{ c.choices.map((x) => `${x.name}（${x.count}件）`).join('・') }}</p>
      <p>次からどれにしますか？</p>
      <div class="conflict-choices">
        <button
          v-for="x in c.choices"
          :key="x.category_id"
          type="button"
          @click="resolveConflict(c.payee, x.category_id)"
        >
          {{ x.name }}
        </button>
        <button type="button" @click="resolveConflict(c.payee, 0)">今回は覚えない</button>
      </div>
      <p class="sub-text">今回の明細の費目は、それぞれ選んだまま取り込みます。</p>
    </div>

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

  <!-- 費目の名前を入れる窓（追加・名前の変更）。費目の一覧の上に重ねて出す -->
  <BaseDialog
    v-if="nameDialog"
    :title="nameDialog.id ? '費目の名前を変える' : '支出の費目を追加'"
    @close="nameDialog = null"
  >
    <form novalidate @submit.prevent="saveName" @keydown.enter="preventImeEnter">
      <div class="field">
        <label for="csv-category-name">名前</label>
        <input id="csv-category-name" v-model="nameText" type="text" />
        <span v-if="nameErrors.name" class="field-error">{{ nameErrors.name }}</span>
      </div>
      <p v-if="nameErrors.form" class="field-error" role="alert">{{ nameErrors.form }}</p>
      <div class="form-buttons">
        <span />
        <button type="submit" class="primary" :disabled="sending">保存</button>
      </div>
    </form>
  </BaseDialog>

  <!-- 費目の一覧（追加・名前の変更） -->
  <BaseDialog v-else-if="editorOpen" title="支出の費目" @close="editorOpen = false">
    <ul class="list">
      <li v-for="c in categories" :key="c.id" class="editor-row">
        <span>{{ c.name }}</span>
        <button type="button" :aria-label="`${c.name}の名前を変える`" @click="openName(c.id)">
          ✎
        </button>
      </li>
    </ul>
    <button type="button" class="add-row" @click="openName(null)">＋ 費目を追加</button>
    <p class="sub-text">
      並び替え・削除は、設定の「選択肢」で行えます。ここで足した費目は、取り込みをやめても残ります。
    </p>
  </BaseDialog>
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

.step-header {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  gap: 8px;
}

.conflict {
  margin: 12px 0;
  padding: 12px;
  border: 1px solid var(--color-danger);
  border-radius: var(--radius);
}

.conflict p {
  margin: 0 0 8px;
}

.conflict-title {
  color: var(--color-danger);
  font-weight: 700;
}

.conflict-choices {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  margin-bottom: 8px;
}

.editor-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  min-height: 52px;
  padding: 4px 8px 4px 16px;
  border-bottom: 1px solid var(--color-border);
}

.editor-row button {
  width: 44px;
  padding: 0;
}

.add-row {
  margin-top: 8px;
  border-style: dashed;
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
