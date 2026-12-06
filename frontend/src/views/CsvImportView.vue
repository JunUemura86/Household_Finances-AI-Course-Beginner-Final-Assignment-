<script setup lang="ts">
// SC-04 CSV 取り込み（F-01〜F-03、D-6 3）
// ① カードとファイルを選んで読み込む（API-05：保存しない）→ ② 費目を確かめる → ③ 取り込む（API-06）
import { computed, onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import {
  NAlert,
  NButton,
  NCheckbox,
  NInput,
  NSelect,
  NStep,
  NSteps,
  NTag,
  NUpload,
  NUploadDragger,
  type UploadFileInfo,
} from 'naive-ui'
import AppIcon from '@/components/AppIcon.vue'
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

// ファイルは、選んだ（置いた）だけではサーバーに送らない。「読み込む」を押したときに送る
const fileList = ref<UploadFileInfo[]>([])

function onFileChange(list: UploadFileInfo[]): void {
  // 新しく選んだら、前のファイルと入れ替える（1つだけ）
  fileList.value = list.slice(-1)
  file.value = fileList.value[0]?.file ?? null
}

const cardOptions = computed(() => cards.value.map((c) => ({ label: c.label, value: c.id })))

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

const rowCategoryOptions = computed(() => [
  { label: '未分類', value: 0 },
  ...categories.value.map((c) => ({ label: c.name, value: c.id })),
  { label: '＋ 新しい費目を追加', value: ADD_CATEGORY },
])

/**
 * 明細の費目を選んだとき。「＋ 新しい費目を追加」なら、名前を入れる窓を開く
 * （選択欄には row.category_id をそのまま渡しているので、選んでいた費目のままになる）
 */
function onCategoryChange(row: PreviewRow, value: number): void {
  if (value === ADD_CATEGORY) {
    openName(null, row)
    return
  }
  row.category_id = value
}

const shortDate = (date: string) => formatDate(date).slice(5)
const dayOf = (date: string) => String(Number(date.slice(8)))
const monthLabel = (date: string) => `${Number(date.slice(5, 7))}月`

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
  <div class="csv-import">
    <RouterLink v-slot="{ navigate }" to="/transactions" custom>
      <NButton text size="large" class="back-link" @click="navigate">
        <template #icon><AppIcon name="chevronLeft" /></template>
        収支一覧へ戻る
      </NButton>
    </RouterLink>

    <!-- 進み具合：① 選ぶ → ② 確認 → ③ 取り込む -->
    <NSteps :current="step" size="small" class="steps">
      <NStep title="カードとファイルを選ぶ" />
      <NStep title="内容を確認する" />
      <NStep title="取り込む" />
    </NSteps>

    <section v-if="step === 1" class="tile">
      <header class="tile-head">
        <span class="icon" aria-hidden="true"><AppIcon name="upload" /></span>
        <h2 class="tile-title">カードとファイルを選ぶ</h2>
      </header>

      <div class="field">
        <span id="csv-card-label" class="field-label">カード</span>
        <NSelect
          :value="cardId || null"
          :options="cardOptions"
          size="large"
          placeholder="使用中の楽天カードがありません"
          :disabled="!cards.length"
          :status="errors.card_id ? 'error' : undefined"
          aria-labelledby="csv-card-label"
          @update:value="(v: number | null) => (cardId = v ?? 0)"
        />
        <span v-if="errors.card_id" class="field-error">{{ errors.card_id }}</span>
        <span v-if="!cards.length" class="sub-text">
          設定の「口座・カード」で、楽天カードを登録してください。
        </span>
      </div>

      <div class="field">
        <span class="field-label">楽天カードの CSV ファイル</span>
        <NUpload
          :default-upload="false"
          :file-list="fileList"
          accept=".csv"
          @update:file-list="onFileChange"
        >
          <NUploadDragger class="dropzone">
            <span class="dropzone-icon" aria-hidden="true"><AppIcon name="file" :size="28" /></span>
            <span class="dropzone-text">ここを押してファイルを選ぶ</span>
            <span class="sub-text">または、CSV ファイルをここに置く（ドラッグ）</span>
          </NUploadDragger>
        </NUpload>
        <span v-if="errors.file" class="field-error">{{ errors.file }}</span>
      </div>

      <NAlert v-if="errors.form" type="error" role="alert" class="alert">{{ errors.form }}</NAlert>
      <div class="form-buttons">
        <span />
        <NButton
          type="primary"
          size="large"
          class="main-button"
          :disabled="!file || !cardId"
          :loading="sending"
          @click="load"
        >
          読み込む
        </NButton>
      </div>
    </section>

    <section v-else class="tile">
      <header class="tile-head">
        <span class="icon" aria-hidden="true"><AppIcon name="check" /></span>
        <h2 class="tile-title">内容を確認する</h2>
        <NButton secondary class="head-button" @click="editorOpen = true">
          <template #icon><AppIcon name="edit" /></template>
          費目を編集
        </NButton>
      </header>

      <!-- 件数のまとめ -->
      <div class="stats">
        <div class="stat">
          <span class="stat-label">新しい明細</span>
          <span class="stat-number">{{ rows.length }}<small>件</small></span>
        </div>
        <div class="stat">
          <span class="stat-label">重複のため飛ばす</span>
          <span class="stat-number">{{ preview?.skipped_count ?? 0 }}<small>件</small></span>
        </div>
        <div class="stat" :class="{ 'stat-alert': unclassified > 0 }">
          <span class="stat-label">未分類</span>
          <span class="stat-number">{{ unclassified }}<small>件</small></span>
        </div>
      </div>

      <ul class="preview">
        <li
          v-for="(r, index) in rows"
          :key="index"
          class="preview-row"
          :class="{ unclassified: r.category_id === 0 }"
        >
          <span class="date-box" :aria-label="shortDate(r.date)">
            <span class="date-month">{{ monthLabel(r.date) }}</span>
            <span class="date-day">{{ dayOf(r.date) }}</span>
          </span>
          <span class="preview-main">
            <span class="payee">{{ r.payee }}</span>
            <span v-if="r.memo" class="memo">{{ r.memo }}</span>
          </span>
          <span class="amount">{{ formatYen(r.amount) }}</span>
          <div class="preview-category">
            <NSelect
              :value="r.category_id"
              :options="rowCategoryOptions"
              :status="r.category_id === 0 ? 'error' : undefined"
              :aria-label="`${r.payee}の費目`"
              @update:value="(v: number) => onCategoryChange(r, v)"
            />
            <NCheckbox v-if="canRemember(r)" v-model:checked="r.remember" class="remember">
              このお店は次から自動でこの費目にする
            </NCheckbox>
          </div>
        </li>
      </ul>

      <NAlert
        v-for="c in conflicts"
        :key="c.payee"
        type="warning"
        title="次から自動の費目が分かれています"
        role="alert"
        class="conflict"
      >
        <p>{{ c.payee }}：{{ c.choices.map((x) => `${x.name}（${x.count}件）`).join('・') }}</p>
        <p>次からどれにしますか？</p>
        <div class="conflict-choices">
          <NButton
            v-for="x in c.choices"
            :key="x.category_id"
            @click="resolveConflict(c.payee, x.category_id)"
          >
            {{ x.name }}
          </NButton>
          <NButton tertiary @click="resolveConflict(c.payee, 0)">今回は覚えない</NButton>
        </div>
        <p class="sub-text">今回の明細の費目は、それぞれ選んだまま取り込みます。</p>
      </NAlert>

      <NAlert v-if="errors.rows" type="error" role="alert" class="alert">{{ errors.rows }}</NAlert>
      <NAlert v-if="errors.items" type="error" role="alert" class="alert">{{
        errors.items
      }}</NAlert>
      <NAlert v-if="errors.form" type="error" role="alert" class="alert">{{ errors.form }}</NAlert>
      <div class="form-buttons">
        <NButton size="large" :disabled="sending" @click="cancel">やめる</NButton>
        <NButton
          type="primary"
          size="large"
          class="main-button"
          :disabled="!rows.length"
          :loading="sending"
          @click="importRows"
        >
          <NTag v-if="rows.length" size="small" round :bordered="false" class="button-count">
            {{ rows.length }}件
          </NTag>
          取り込む
        </NButton>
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
          <NInput
            v-model:value="nameText"
            size="large"
            :status="nameErrors.name ? 'error' : undefined"
            :input-props="{ id: 'csv-category-name' }"
          />
          <span v-if="nameErrors.name" class="field-error">{{ nameErrors.name }}</span>
        </div>
        <NAlert v-if="nameErrors.form" type="error" role="alert">{{ nameErrors.form }}</NAlert>
        <div class="form-buttons">
          <span />
          <NButton
            type="primary"
            size="large"
            attr-type="submit"
            class="main-button"
            :loading="sending"
            :disabled="sending"
          >
            保存
          </NButton>
        </div>
      </form>
    </BaseDialog>

    <!-- 費目の一覧（追加・名前の変更） -->
    <BaseDialog v-else-if="editorOpen" title="支出の費目" @close="editorOpen = false">
      <ul class="editor-list">
        <li v-for="c in categories" :key="c.id" class="editor-row">
          <span>{{ c.name }}</span>
          <NButton
            quaternary
            circle
            size="large"
            :aria-label="`${c.name}の名前を変える`"
            @click="openName(c.id)"
          >
            <template #icon><AppIcon name="edit" /></template>
          </NButton>
        </li>
      </ul>
      <NButton dashed size="large" class="add-row" @click="openName(null)">
        <template #icon><AppIcon name="plus" /></template>
        費目を追加
      </NButton>
      <p class="sub-text">
        並び替え・削除は、設定の「選択肢」で行えます。ここで足した費目は、取り込みをやめても残ります。
      </p>
    </BaseDialog>
  </div>
</template>

<style scoped>
.csv-import {
  max-width: 880px;
  font-variant-numeric: tabular-nums;
}

.back-link {
  min-height: 44px;
  margin-bottom: 8px;
}

.steps {
  margin-bottom: 20px;
}

/* ---- カード（ホームと同じ見た目） ---- */
.tile {
  padding: 20px;
  border: 1px solid #e6eaf0;
  border-radius: 14px;
  background: #fff;
  box-shadow:
    0 1px 2px rgba(16, 24, 40, 0.04),
    0 4px 12px rgba(16, 24, 40, 0.06);
}

.tile-head {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-bottom: 18px;
}

.tile-title {
  margin: 0;
  font-size: 16px;
  font-weight: 700;
}

.icon {
  display: inline-flex;
  flex: none;
  align-items: center;
  justify-content: center;
  width: 34px;
  height: 34px;
  border-radius: 10px;
  background: var(--color-primary-light);
  color: var(--color-primary);
}

.head-button {
  margin-left: auto;
}

.alert {
  margin-top: 12px;
}

.main-button {
  min-width: 140px;
}

/* ---- ① ファイルを置く枠 ---- */
.dropzone {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 4px;
  padding: 28px 16px;
}

.dropzone-icon {
  display: inline-flex;
  margin-bottom: 4px;
  color: var(--color-primary);
}

.dropzone-text {
  color: var(--color-primary);
  font-weight: 700;
}

/* ---- ② 件数のまとめ ---- */
.stats {
  display: grid;
  grid-template-columns: repeat(3, 1fr);
  gap: 8px;
  margin-bottom: 16px;
}

.stat {
  display: flex;
  flex-direction: column;
  gap: 2px;
  padding: 10px 14px;
  border-radius: 10px;
  background: #f1f4f8;
}

.stat-label {
  color: var(--color-sub);
  font-size: 12px;
}

.stat-number {
  font-size: 22px;
  font-weight: 700;
  line-height: 1.2;
}

.stat-number small {
  margin-left: 2px;
  font-size: 13px;
  font-weight: 400;
}

.stat-alert {
  background: #fdecec;
  color: var(--color-danger);
}

.stat-alert .stat-label {
  color: var(--color-danger);
}

/* ---- ② 明細の一覧 ---- */
.preview {
  margin: 0;
  padding: 0;
  list-style: none;
  border-top: 1px solid #eef1f5;
}

/* スマホ：日付・お店・金額を1行目に、費目を2行目に置く */
.preview-row {
  display: grid;
  grid-template-columns: auto 1fr auto;
  align-items: center;
  gap: 8px 12px;
  padding: 12px 4px;
  border-bottom: 1px solid #eef1f5;
}

.preview-category {
  display: flex;
  flex-direction: column;
  gap: 6px;
  grid-column: 1 / -1;
}

/* PC：費目も同じ行に並べる */
@media (min-width: 768px) {
  .preview-row {
    grid-template-columns: auto 1fr 240px auto;
  }

  .preview-category {
    grid-column: 3;
    grid-row: 1;
  }
}

.date-box {
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  width: 42px;
  height: 42px;
  border-radius: 10px;
  background: #f1f4f8;
  line-height: 1.1;
}

.date-month {
  color: var(--color-sub);
  font-size: 10px;
}

.date-day {
  font-size: 17px;
  font-weight: 700;
}

.unclassified .date-box {
  background: #fdecec;
}

.preview-main {
  display: flex;
  flex-direction: column;
  min-width: 0;
}

.payee {
  overflow: hidden;
  font-weight: 600;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.memo {
  color: var(--color-sub);
  font-size: 13px;
}

.amount {
  font-size: 16px;
  font-weight: 700;
  text-align: right;
}

.remember {
  font-size: 13px;
}

/* ---- 食い違い ---- */
.conflict {
  margin-top: 12px;
}

.conflict p {
  margin: 0 0 8px;
}

.conflict-choices {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  margin-bottom: 8px;
}

.button-count {
  margin-right: 6px;
  background: rgba(255, 255, 255, 0.2);
  color: #fff;
}

/* ---- 費目の一覧の窓 ---- */
.editor-list {
  margin: 0 0 12px;
  padding: 0;
  list-style: none;
  border: 1px solid #e6eaf0;
  border-radius: 10px;
}

.editor-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  min-height: 52px;
  padding: 4px 8px 4px 16px;
  border-bottom: 1px solid #eef1f5;
}

.editor-row:last-child {
  border-bottom: none;
}

.add-row {
  margin-bottom: 8px;
}
</style>
