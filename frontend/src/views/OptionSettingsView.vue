<script setup lang="ts">
// SC-15 選択肢の管理（設定）（F-03、F-09、F-18、D-4 3-5）
// 費目・保険の種類：並び替え（↑↓）・名前を変える・削除・追加。振り分けルール：直す・削除
// 入力の確かめはサーバーが行い、間違いは項目の横に出す（D-4 1-5）
import { computed, onMounted, ref } from 'vue'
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
  <SettingsTabs />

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

  <p v-if="loading" class="sub-text">読み込み中…</p>
  <p v-else-if="loadError" class="field-error" role="alert">{{ loadError }}</p>

  <!-- 費目 -->
  <template v-else-if="tab === 'categories'">
    <section v-for="group in categoryGroups" :key="group.kind" class="section">
      <h2 class="section-title">{{ group.label }}</h2>
      <ul class="list">
        <li v-for="(c, index) in group.items" :key="c.id" class="option-row">
          <span class="option-name">{{ c.name }}</span>
          <span class="option-buttons">
            <button
              type="button"
              :disabled="index === 0 || sending"
              :aria-label="`${c.name}を上へ`"
              @click="moveCategory(group.items, c.id, -1)"
            >
              ↑
            </button>
            <button
              type="button"
              :disabled="index === group.items.length - 1 || sending"
              :aria-label="`${c.name}を下へ`"
              @click="moveCategory(group.items, c.id, 1)"
            >
              ↓
            </button>
            <button
              type="button"
              :aria-label="`${c.name}の名前を変える`"
              @click="openName('category', c.id, c.kind)"
            >
              ✎
            </button>
            <button
              type="button"
              class="danger-outline"
              :disabled="sending"
              :aria-label="`${c.name}を消す`"
              @click="removeCategory(c.id, c.name)"
            >
              ✕
            </button>
          </span>
        </li>
      </ul>
      <button type="button" class="add-row" @click="openName('category', null, group.kind)">
        ＋ {{ group.label }}の費目を追加
      </button>
    </section>
    <p class="sub-text">
      使われている費目を消すと、一覧から見えなくなります。過去の収支はそのまま残ります。
    </p>
  </template>

  <!-- 保険の種類 -->
  <section v-else-if="tab === 'insuranceTypes'" class="section">
    <ul class="list">
      <li v-for="(t, index) in insuranceTypes" :key="t.id" class="option-row">
        <span class="option-name">{{ t.name }}</span>
        <span class="option-buttons">
          <button
            type="button"
            :disabled="index === 0 || sending"
            :aria-label="`${t.name}を上へ`"
            @click="moveInsuranceType(t.id, -1)"
          >
            ↑
          </button>
          <button
            type="button"
            :disabled="index === insuranceTypes.length - 1 || sending"
            :aria-label="`${t.name}を下へ`"
            @click="moveInsuranceType(t.id, 1)"
          >
            ↓
          </button>
          <button
            type="button"
            :aria-label="`${t.name}の名前を変える`"
            @click="openName('insuranceType', t.id)"
          >
            ✎
          </button>
          <button
            type="button"
            class="danger-outline"
            :disabled="sending"
            :aria-label="`${t.name}を消す`"
            @click="removeInsuranceType(t.id, t.name)"
          >
            ✕
          </button>
        </span>
      </li>
    </ul>
    <button type="button" class="add-row" @click="openName('insuranceType', null)">
      ＋ 保険の種類を追加
    </button>
  </section>

  <!-- 振り分けルール -->
  <section v-else class="section">
    <p class="sub-text">
      CSV
      の取り込みで「このお店は次から自動」にしたときに作られます。支出先にキーワードが含まれていたら、その費目になります。行を押すと直せます。
    </p>
    <ul v-if="rules.length" class="list">
      <li v-for="r in rules" :key="r.id">
        <button type="button" class="list-row" @click="openRule(r.id)">
          <span>「{{ r.keyword }}」</span>
          <span>→ {{ categoryName(r.category_id) }}</span>
        </button>
      </li>
    </ul>
    <p v-else class="sub-text">まだルールはありません。</p>
  </section>

  <BaseDialog
    v-if="nameDialog"
    :title="`${nameDialog.target === 'category' ? '費目' : '保険の種類'}を${nameDialog.id ? '直す' : '追加'}`"
    @close="nameDialog = null"
  >
    <form novalidate @submit.prevent="saveName" @keydown.enter="preventImeEnter">
      <div class="field">
        <label for="opt-name">名前</label>
        <input id="opt-name" v-model="nameText" type="text" />
        <span v-if="nameErrors.name" class="field-error">{{ nameErrors.name }}</span>
      </div>
      <p v-if="nameErrors.form" class="field-error" role="alert">{{ nameErrors.form }}</p>
      <div class="form-buttons">
        <span />
        <button type="submit" class="primary" :disabled="sending">保存</button>
      </div>
    </form>
  </BaseDialog>

  <BaseDialog v-if="ruleDialog !== null" title="振り分けルールを直す" @close="ruleDialog = null">
    <form novalidate @submit.prevent="saveRule" @keydown.enter="preventImeEnter">
      <div class="field">
        <label for="rule-keyword">キーワード（支出先にこの文字が含まれていたら）</label>
        <input id="rule-keyword" v-model="ruleForm.keyword" type="text" />
        <span class="sub-text"
          >短くすると、同じ会社のどのお店にも効きます（例：「〇〇スーパー
          駅前店」→「〇〇スーパー」）。</span
        >
        <span v-if="ruleErrors.keyword" class="field-error">{{ ruleErrors.keyword }}</span>
      </div>
      <div class="field">
        <label for="rule-category">振り分ける費目</label>
        <select id="rule-category" v-model.number="ruleForm.category_id">
          <option :value="0" disabled>選ぶ</option>
          <option v-for="c in expenseCategories" :key="c.id" :value="c.id">{{ c.name }}</option>
        </select>
        <span v-if="ruleErrors.category_id" class="field-error">{{ ruleErrors.category_id }}</span>
      </div>
      <p v-if="ruleErrors.form" class="field-error" role="alert">{{ ruleErrors.form }}</p>
      <div class="form-buttons">
        <button type="button" class="danger" :disabled="sending" @click="removeRule">削除</button>
        <button type="submit" class="primary" :disabled="sending">保存</button>
      </div>
    </form>
  </BaseDialog>
</template>

<style scoped>
.sub-tabs {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  margin-bottom: 16px;
}

.sub-tab {
  border-radius: 999px;
}

.sub-tab.active {
  border-color: var(--color-primary);
  background: var(--color-primary-light);
  color: var(--color-primary);
  font-weight: 700;
}

.section {
  margin-bottom: 20px;
}

.section-title {
  margin: 0 0 8px;
  font-size: 16px;
}

.option-row {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  min-height: 56px;
  padding: 4px 8px 4px 16px;
  border-bottom: 1px solid var(--color-border);
}

.option-row:last-child {
  border-bottom: none;
}

.option-name {
  min-width: 0;
  overflow-wrap: anywhere;
}

.option-buttons {
  display: flex;
  flex-shrink: 0;
  gap: 4px;
}

.option-buttons button {
  width: 44px;
  padding: 0;
}

.option-buttons button:disabled {
  color: var(--color-border);
  cursor: default;
}

.danger-outline {
  border-color: var(--color-danger);
  color: var(--color-danger);
}

.add-row {
  margin-top: 8px;
  border-style: dashed;
}
</style>
