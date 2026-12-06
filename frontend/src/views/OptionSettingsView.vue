<script setup lang="ts">
// SC-15 選択肢の管理（設定）（F-03、F-09、F-18、D-4 3-5）
// 費目・保険の種類：並び替え（↑↓）・名前を変える・削除・追加。振り分けルール：直す・削除
// 入力の確かめはサーバーが行い、間違いは項目の横に出す（D-4 1-5）
import { computed, onMounted, ref } from 'vue'
import { NAlert, NButton, NEmpty, NInput, NSelect, NSpin, NTag } from 'naive-ui'
import AppIcon from '@/components/AppIcon.vue'
import BaseDialog from '@/components/BaseDialog.vue'
import SettingsTabs from '@/components/SettingsTabs.vue'
import { confirmDialog } from '@/components/useConfirm'
import { showToast } from '@/components/useToast'
import { asApiError } from '@/api/client'
import {
  createCategory,
  createInsuranceType,
  deleteCategory,
  deleteCategoryRule,
  deleteInsuranceType,
  fetchCategories,
  fetchCategoryRules,
  fetchInsuranceTypes,
  renameCategory,
  renameInsuranceType,
  saveCategoryOrder,
  saveInsuranceTypeOrder,
  updateCategoryRule,
} from '@/api/settings'
import type { Category, CategoryRule, InsuranceType } from '@/types/models'
import type { Kind } from '@/types/codes'
import { preventImeEnter } from '@/utils/ime'

type Tab = 'categories' | 'insuranceTypes' | 'rules'
const tab = ref<Tab>('categories')
const subTabs: { key: Tab; label: string }[] = [
  { key: 'categories', label: '費目' },
  { key: 'insuranceTypes', label: '保険の種類' },
  { key: 'rules', label: '振り分けルール' },
]

// ---- 一覧の読み込み ----
const categories = ref<Category[]>([])
const insuranceTypes = ref<InsuranceType[]>([])
const rules = ref<CategoryRule[]>([])
const loading = ref(true)
const loadError = ref('')

async function load(): Promise<void> {
  try {
    ;[categories.value, insuranceTypes.value, rules.value] = await Promise.all([
      fetchCategories(),
      fetchInsuranceTypes(),
      fetchCategoryRules(),
    ])
    loadError.value = ''
  } catch (e) {
    loadError.value = asApiError(e).message
  } finally {
    loading.value = false
  }
}
onMounted(load)

// 保存・削除・並び替えの途中は、ボタンを押せないようにする（二重に送らないため）
const sending = ref(false)

/**
 * 保存・削除などを送り、うまくいったら一覧を読み込み直す。
 * うまくいかなければ、項目ごとのメッセージを返す（項目に結び付かないものは form に入れる）
 */
async function send(
  action: () => Promise<unknown>,
  doneMessage: string,
): Promise<Record<string, string> | null> {
  sending.value = true
  try {
    await action()
    showToast(doneMessage)
    await load()
    return null
  } catch (e) {
    const error = asApiError(e)
    const fields = error.fieldMessages()
    return Object.keys(fields).length ? fields : { form: error.message }
  } finally {
    sending.value = false
  }
}

/** 一覧から直接押す操作（並び替え・削除）は、うまくいかなければお知らせで出す */
async function sendFromList(action: () => Promise<unknown>, doneMessage: string): Promise<void> {
  const errors = await send(action, doneMessage)
  if (errors) showToast(Object.values(errors).join('\n'))
}

// ---- 並び替え（API-34・API-39：全部の並びをまとめて保存する） ----

/** 同じまとまり（visible）の中で、1つ上（-1）か下（+1）と入れ替えた、全部の並びの番号を返す */
function movedIds<T extends { id: number }>(
  list: T[],
  visible: T[],
  id: number,
  step: -1 | 1,
): number[] | null {
  const pos = visible.findIndex((x) => x.id === id)
  const other = visible[pos + step]
  if (!other) return null
  const ids = list.map((x) => x.id)
  const a = ids.indexOf(id)
  const b = ids.indexOf(other.id)
  ;[ids[a], ids[b]] = [ids[b], ids[a]]
  return ids
}

function moveCategory(visible: Category[], id: number, step: -1 | 1): void {
  const ids = movedIds(categories.value, visible, id, step)
  if (ids) void sendFromList(() => saveCategoryOrder(ids), '並び順を保存しました')
}

function moveInsuranceType(id: number, step: -1 | 1): void {
  const ids = movedIds(insuranceTypes.value, insuranceTypes.value, id, step)
  if (ids) void sendFromList(() => saveInsuranceTypeOrder(ids), '並び順を保存しました')
}

// ---- 費目 ----
const categoryGroups = computed(() =>
  (['expense', 'income'] as Kind[]).map((kind) => ({
    kind,
    label: kind === 'expense' ? '支出' : '収入',
    items: categories.value.filter((c) => c.kind === kind),
  })),
)

const expenseCategories = computed(() => categories.value.filter((c) => c.kind === 'expense'))

/** 振り分け先の費目の表示。消した（非表示にした）費目は一覧に来ないので、そう表示する */
function categoryName(id: number): string {
  return categories.value.find((c) => c.id === id)?.name ?? '（消した費目）'
}

// ---- 名前を変える・追加する（費目・保険の種類で共通の入力の枠） ----
const nameDialog = ref<{
  target: 'category' | 'insuranceType'
  id: number | null
  kind: Kind
} | null>(null)
const nameText = ref('')
const nameErrors = ref<Record<string, string>>({})

function openName(target: 'category' | 'insuranceType', id: number | null, kind: Kind = 'expense') {
  const list = target === 'category' ? categories.value : insuranceTypes.value
  nameText.value = list.find((x) => x.id === id)?.name ?? ''
  nameErrors.value = {}
  nameDialog.value = { target, id, kind }
}

async function saveName(): Promise<void> {
  const d = nameDialog.value
  if (!d) return
  const name = nameText.value
  const action =
    d.target === 'category'
      ? () => (d.id ? renameCategory(d.id, name) : createCategory({ name, kind: d.kind }))
      : () => (d.id ? renameInsuranceType(d.id, name) : createInsuranceType(name))
  const errors = await send(action, '保存しました')
  if (errors) nameErrors.value = errors
  else nameDialog.value = null
}

async function removeCategory(id: number, name: string): Promise<void> {
  const ok = await confirmDialog(
    `費目「${name}」を消しますか？\nこれまでの収支に付いている費目は、そのまま残ります。\nこの費目への振り分けルールも消えます。`,
    { okLabel: '消す', danger: true },
  )
  if (ok) await sendFromList(() => deleteCategory(id), '消しました')
}

async function removeInsuranceType(id: number, name: string): Promise<void> {
  const ok = await confirmDialog(`保険の種類「${name}」を消しますか？`, {
    okLabel: '消す',
    danger: true,
  })
  if (ok) await sendFromList(() => deleteInsuranceType(id), '消しました')
}

// 振り分ける費目の選択欄（NSelect）の選択肢。まだ選んでいない（0）ときは `|| null` を付けて渡す
const expenseCategoryOptions = computed(() =>
  expenseCategories.value.map((c) => ({ label: c.name, value: c.id })),
)

// ---- 振り分けルール（API-40〜API-42：作るのは CSV の取り込みのときだけ） ----
const ruleDialog = ref<number | null>(null)
const ruleForm = ref({ keyword: '', category_id: 0 })
const ruleErrors = ref<Record<string, string>>({})

function openRule(id: number): void {
  const r = rules.value.find((x) => x.id === id)
  // 振り分け先の費目を消していたら、選び直してもらう
  const categoryId = r && expenseCategories.value.some((c) => c.id === r.category_id)
  ruleForm.value = { keyword: r?.keyword ?? '', category_id: categoryId ? r.category_id : 0 }
  ruleErrors.value = {}
  ruleDialog.value = id
}

async function saveRule(): Promise<void> {
  const id = ruleDialog.value
  if (id === null) return
  const errors = await send(() => updateCategoryRule(id, { ...ruleForm.value }), '保存しました')
  if (errors) ruleErrors.value = errors
  else ruleDialog.value = null
}

async function removeRule(): Promise<void> {
  const id = ruleDialog.value
  if (id === null) return
  const ok = await confirmDialog('この振り分けルールを消しますか？', {
    okLabel: '消す',
    danger: true,
  })
  if (!ok) return
  const errors = await send(() => deleteCategoryRule(id), '消しました')
  if (errors) ruleErrors.value = errors
  else ruleDialog.value = null
}
</script>

<template>
  <div class="option-settings">
    <SettingsTabs />

    <!-- 中のタブ（上の設定のタブと同じ形で、少し小さくする） -->
    <nav class="sub-tabs" aria-label="選択肢の種類">
      <button
        v-for="t in subTabs"
        :key="t.key"
        type="button"
        class="sub-tab"
        :class="{ active: tab === t.key }"
        :aria-pressed="tab === t.key"
        @click="tab = t.key"
      >
        {{ t.label }}
      </button>
    </nav>

    <div v-if="loading" class="loading">
      <NSpin size="small" />
      <span>読み込み中…</span>
    </div>
    <NAlert v-else-if="loadError" type="error" role="alert">{{ loadError }}</NAlert>

    <!-- 費目：支出・収入のカード（PC では左右に並べる） -->
    <template v-else-if="tab === 'categories'">
      <div class="option-grid">
        <section
          v-for="group in categoryGroups"
          :key="group.kind"
          class="tile"
          :aria-labelledby="`group-${group.kind}`"
        >
          <header class="tile-head">
            <span
              class="icon"
              :class="group.kind === 'expense' ? 'icon-red' : 'icon-green'"
              aria-hidden="true"
              ><AppIcon name="book"
            /></span>
            <h2 :id="`group-${group.kind}`" class="tile-title">{{ group.label }}の費目</h2>
            <span class="chip">{{ group.items.length }}件</span>
          </header>
          <ul class="option-list">
            <li v-for="(c, index) in group.items" :key="c.id" class="option-row">
              <span class="option-name">{{ c.name }}</span>
              <span class="option-buttons">
                <NButton
                  quaternary
                  circle
                  size="large"
                  :disabled="index === 0 || sending"
                  :aria-label="`${c.name}を上へ`"
                  @click="moveCategory(group.items, c.id, -1)"
                >
                  <template #icon><AppIcon name="chevronUp" /></template>
                </NButton>
                <NButton
                  quaternary
                  circle
                  size="large"
                  :disabled="index === group.items.length - 1 || sending"
                  :aria-label="`${c.name}を下へ`"
                  @click="moveCategory(group.items, c.id, 1)"
                >
                  <template #icon><AppIcon name="chevronDown" /></template>
                </NButton>
                <NButton
                  quaternary
                  circle
                  size="large"
                  :aria-label="`${c.name}の名前を変える`"
                  @click="openName('category', c.id, c.kind)"
                >
                  <template #icon><AppIcon name="edit" /></template>
                </NButton>
                <NButton
                  quaternary
                  circle
                  size="large"
                  type="error"
                  :disabled="sending"
                  :aria-label="`${c.name}を消す`"
                  @click="removeCategory(c.id, c.name)"
                >
                  <template #icon><AppIcon name="close" /></template>
                </NButton>
              </span>
            </li>
          </ul>
          <NButton
            dashed
            size="large"
            class="add-row"
            @click="openName('category', null, group.kind)"
          >
            <template #icon><AppIcon name="plus" /></template>
            {{ group.label }}の費目を追加
          </NButton>
        </section>
      </div>
      <p class="hint">
        使われている費目を消すと、一覧から見えなくなります。過去の収支はそのまま残ります。
      </p>
    </template>

    <!-- 保険の種類 -->
    <section v-else-if="tab === 'insuranceTypes'" class="tile narrow" aria-labelledby="types-title">
      <header class="tile-head">
        <span class="icon icon-green" aria-hidden="true"><AppIcon name="shield" /></span>
        <h2 id="types-title" class="tile-title">保険の種類</h2>
        <span class="chip">{{ insuranceTypes.length }}件</span>
      </header>
      <ul class="option-list">
        <li v-for="(t, index) in insuranceTypes" :key="t.id" class="option-row">
          <span class="option-name">{{ t.name }}</span>
          <span class="option-buttons">
            <NButton
              quaternary
              circle
              size="large"
              :disabled="index === 0 || sending"
              :aria-label="`${t.name}を上へ`"
              @click="moveInsuranceType(t.id, -1)"
            >
              <template #icon><AppIcon name="chevronUp" /></template>
            </NButton>
            <NButton
              quaternary
              circle
              size="large"
              :disabled="index === insuranceTypes.length - 1 || sending"
              :aria-label="`${t.name}を下へ`"
              @click="moveInsuranceType(t.id, 1)"
            >
              <template #icon><AppIcon name="chevronDown" /></template>
            </NButton>
            <NButton
              quaternary
              circle
              size="large"
              :aria-label="`${t.name}の名前を変える`"
              @click="openName('insuranceType', t.id)"
            >
              <template #icon><AppIcon name="edit" /></template>
            </NButton>
            <NButton
              quaternary
              circle
              size="large"
              type="error"
              :disabled="sending"
              :aria-label="`${t.name}を消す`"
              @click="removeInsuranceType(t.id, t.name)"
            >
              <template #icon><AppIcon name="close" /></template>
            </NButton>
          </span>
        </li>
      </ul>
      <NButton dashed size="large" class="add-row" @click="openName('insuranceType', null)">
        <template #icon><AppIcon name="plus" /></template>
        保険の種類を追加
      </NButton>
    </section>

    <!-- 振り分けルール -->
    <section v-else class="tile narrow" aria-labelledby="rules-title">
      <header class="tile-head">
        <span class="icon icon-blue" aria-hidden="true"><AppIcon name="tag" /></span>
        <h2 id="rules-title" class="tile-title">振り分けルール</h2>
        <span class="chip">{{ rules.length }}件</span>
      </header>
      <p class="sub-text note">
        CSV
        の取り込みで「このお店は次から自動」にしたときに作られます。支出先にキーワードが含まれていたら、その費目になります。行を押すと直せます。
      </p>
      <ul v-if="rules.length" class="option-list">
        <li v-for="r in rules" :key="r.id">
          <button type="button" class="rule-row" @click="openRule(r.id)">
            <span class="rule-keyword">「{{ r.keyword }}」</span>
            <span class="rule-arrow" aria-hidden="true">→</span>
            <span class="visually-hidden">は</span>
            <NTag size="small" round :bordered="false" type="info">{{
              categoryName(r.category_id)
            }}</NTag>
            <AppIcon name="chevronRight" :size="18" class="chevron" />
          </button>
        </li>
      </ul>
      <NEmpty v-else size="small" description="まだルールはありません。" class="empty" />
    </section>

    <BaseDialog
      v-if="nameDialog"
      :title="`${nameDialog.target === 'category' ? '費目' : '保険の種類'}を${nameDialog.id ? '直す' : '追加'}`"
      @close="nameDialog = null"
    >
      <form novalidate @submit.prevent="saveName" @keydown.enter="preventImeEnter">
        <div class="field">
          <label for="opt-name">名前</label>
          <NInput
            v-model:value="nameText"
            size="large"
            :status="nameErrors.name ? 'error' : undefined"
            :input-props="{ id: 'opt-name' }"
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
            class="save-button"
            :loading="sending"
            :disabled="sending"
          >
            保存
          </NButton>
        </div>
      </form>
    </BaseDialog>

    <BaseDialog v-if="ruleDialog !== null" title="振り分けルールを直す" @close="ruleDialog = null">
      <form novalidate @submit.prevent="saveRule" @keydown.enter="preventImeEnter">
        <div class="field">
          <label for="rule-keyword">キーワード（支出先にこの文字が含まれていたら）</label>
          <NInput
            v-model:value="ruleForm.keyword"
            size="large"
            :status="ruleErrors.keyword ? 'error' : undefined"
            :input-props="{ id: 'rule-keyword' }"
          />
          <span class="sub-text"
            >短くすると、同じ会社のどのお店にも効きます（例：「〇〇スーパー
            駅前店」→「〇〇スーパー」）。</span
          >
          <span v-if="ruleErrors.keyword" class="field-error">{{ ruleErrors.keyword }}</span>
        </div>
        <div class="field">
          <span id="rule-category-label" class="field-label">振り分ける費目</span>
          <NSelect
            :value="ruleForm.category_id || null"
            :options="expenseCategoryOptions"
            size="large"
            placeholder="選ぶ"
            :status="ruleErrors.category_id ? 'error' : undefined"
            aria-labelledby="rule-category-label"
            @update:value="(v: number | null) => (ruleForm.category_id = v ?? 0)"
          />
          <span v-if="ruleErrors.category_id" class="field-error">{{
            ruleErrors.category_id
          }}</span>
        </div>
        <NAlert v-if="ruleErrors.form" type="error" role="alert">{{ ruleErrors.form }}</NAlert>
        <div class="form-buttons">
          <NButton type="error" secondary size="large" :disabled="sending" @click="removeRule">
            削除
          </NButton>
          <NButton
            type="primary"
            size="large"
            attr-type="submit"
            class="save-button"
            :loading="sending"
            :disabled="sending"
          >
            保存
          </NButton>
        </div>
      </form>
    </BaseDialog>
  </div>
</template>

<style scoped>
/* ---- 中のタブ（PillTabs と同じ形で、少し小さく） ---- */
.sub-tabs {
  display: flex;
  gap: 4px;
  margin: 0 0 16px;
  padding: 3px;
  border-radius: 10px;
  background: #eef1f5;
}

.sub-tab {
  flex: 1;
  min-height: 44px;
  padding: 0 10px;
  border: none;
  border-radius: 8px;
  background: none;
  color: var(--color-sub);
  font-size: 14px;
  font-weight: 600;
  white-space: nowrap;
  transition:
    background 0.15s,
    color 0.15s;
}

.sub-tab:hover {
  color: var(--color-text);
}

.sub-tab.active {
  background: #fff;
  color: var(--color-primary);
  box-shadow: 0 1px 2px rgba(16, 24, 40, 0.08);
}

@media (min-width: 768px) {
  .sub-tabs {
    display: inline-flex;
  }

  .sub-tab {
    flex: 0 0 auto;
    padding: 0 20px;
  }
}

.loading {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 8px;
  padding: 32px;
  color: var(--color-sub);
}

/* ---- 並べ方 ---- */
.option-grid {
  display: grid;
  gap: 16px;
}

@media (min-width: 1024px) {
  .option-grid {
    grid-template-columns: 1fr 1fr;
    align-items: start;
  }

  /* 1つだけのカードは、横に広がりすぎないようにする */
  .narrow {
    max-width: 640px;
  }
}

/* ---- カード（ホームと同じ見た目） ---- */
.tile {
  display: flex;
  flex-direction: column;
  min-width: 0;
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
  margin-bottom: 12px;
}

.tile-title {
  margin: 0;
  font-size: 16px;
  font-weight: 700;
}

.chip {
  margin-left: auto;
  padding: 2px 10px;
  border-radius: 999px;
  background: #f1f4f8;
  color: var(--color-sub);
  font-size: 12px;
  white-space: nowrap;
}

.icon {
  display: inline-flex;
  flex: none;
  align-items: center;
  justify-content: center;
  width: 34px;
  height: 34px;
  border-radius: 10px;
}

.icon-blue {
  background: var(--color-primary-light);
  color: var(--color-primary);
}

.icon-green {
  background: #e7f5ec;
  color: #1e8e3e;
}

.icon-red {
  background: #fdecec;
  color: #c62828;
}

.note {
  margin: 0 0 12px;
}

.empty {
  padding: 12px 0;
}

.hint {
  margin: 12px 4px 0;
  color: var(--color-sub);
  font-size: 13px;
}

/* ---- 行 ---- */
.option-list {
  margin: 0 0 12px;
  padding: 0;
  list-style: none;
  border: 1px solid #e6eaf0;
  border-radius: 10px;
  overflow: hidden;
}

.option-row,
.option-list > li {
  border-bottom: 1px solid #eef1f5;
}

.option-row:last-child,
.option-list > li:last-child {
  border-bottom: none;
}

.option-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  min-height: 56px;
  padding: 4px 6px 4px 16px;
}

.option-row:hover {
  background: #f8fafc;
}

.option-name {
  min-width: 0;
  font-weight: 600;
  overflow-wrap: anywhere;
}

.option-buttons {
  display: flex;
  flex-shrink: 0;
  gap: 2px;
}

.rule-row {
  display: flex;
  align-items: center;
  gap: 8px;
  width: 100%;
  min-height: 56px;
  padding: 8px 12px 8px 16px;
  border: none;
  border-radius: 0;
  background: none;
  color: inherit;
  text-align: left;
}

.rule-row:hover {
  background: #f8fafc;
}

.rule-keyword {
  min-width: 0;
  font-weight: 600;
  overflow-wrap: anywhere;
}

.rule-arrow {
  color: var(--color-sub);
}

.chevron {
  margin-left: auto;
  color: #a8b3c0;
}

.add-row {
  align-self: flex-start;
}

.save-button {
  min-width: 120px;
}
</style>
