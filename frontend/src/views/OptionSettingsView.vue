<script setup lang="ts">
// SC-15 選択肢の管理（設定）（F-03、F-09、F-18）
// 費目・保険の種類：並び替え（↑↓）・名前を変える・削除・追加。振り分けルール：直す・削除
import { computed, ref } from 'vue'
import BaseDialog from '@/components/BaseDialog.vue'
import SettingsTabs from '@/components/SettingsTabs.vue'
import { confirmDialog } from '@/components/useConfirm'
import { showToast } from '@/components/useToast'
import { mockDb, nextId } from '@/mock/data'
import { categoryName, deleteCategory, deleteInsuranceType, expenseCategories } from '@/mock/api'
import type { Kind } from '@/types/codes'
import { preventImeEnter } from '@/utils/ime'

type Tab = 'categories' | 'insuranceTypes' | 'rules'
const tab = ref<Tab>('categories')
const subTabs: { key: Tab; label: string }[] = [
  { key: 'categories', label: '費目' },
  { key: 'insuranceTypes', label: '保険の種類' },
  { key: 'rules', label: '振り分けルール' },
]

// ---- 並び替え（API-34・API-39：全部の並びをまとめて保存する） ----

/** 同じまとまりの中で、1つ上（-1）か下（+1）と入れ替える */
function move<T extends { id: number }>(list: T[], visible: T[], id: number, step: -1 | 1): void {
  const pos = visible.findIndex((x) => x.id === id)
  const other = visible[pos + step]
  if (!other) return
  const a = list.findIndex((x) => x.id === id)
  const b = list.findIndex((x) => x.id === other.id)
  ;[list[a], list[b]] = [list[b], list[a]]
}

// ---- 費目 ----
const categoryGroups = computed(() =>
  (['expense', 'income'] as Kind[]).map((kind) => ({
    kind,
    label: kind === 'expense' ? '支出' : '収入',
    items: mockDb.categories.filter((c) => c.kind === kind && c.is_active),
  })),
)

// ---- 保険の種類 ----
const insuranceTypes = computed(() => mockDb.insuranceTypes.filter((t) => t.is_active))

// ---- 名前を変える・追加する（費目・保険の種類で共通の入力の枠） ----
const nameDialog = ref<{
  target: 'category' | 'insuranceType'
  id: number | null
  kind: Kind
} | null>(null)
const nameText = ref('')
const nameError = ref('')

function openName(target: 'category' | 'insuranceType', id: number | null, kind: Kind = 'expense') {
  const list = target === 'category' ? mockDb.categories : mockDb.insuranceTypes
  nameText.value = list.find((x) => x.id === id)?.name ?? ''
  nameError.value = ''
  nameDialog.value = { target, id, kind }
}

function saveName(): void {
  const d = nameDialog.value
  if (!d) return
  const name = nameText.value.trim()
  if (!name) {
    nameError.value = '名前を入力してください'
    return
  }
  if (d.target === 'category') {
    const same = mockDb.categories.find(
      (c) => c.is_active && c.kind === d.kind && c.name === name && c.id !== d.id,
    )
    if (same) {
      nameError.value = '同じ名前の費目がすでにあります'
      return
    }
    const found = mockDb.categories.find((c) => c.id === d.id)
    if (found) found.name = name
    else
      mockDb.categories.push({ id: nextId(mockDb.categories), name, kind: d.kind, is_active: true })
  } else {
    const found = mockDb.insuranceTypes.find((t) => t.id === d.id)
    if (found) found.name = name
    else mockDb.insuranceTypes.push({ id: nextId(mockDb.insuranceTypes), name, is_active: true })
  }
  showToast('保存しました')
  nameDialog.value = null
}

async function removeCategory(id: number, name: string): Promise<void> {
  const ok = await confirmDialog(
    `費目「${name}」を消しますか？\nこれまでの収支に付いている費目は、そのまま残ります。`,
    { okLabel: '消す', danger: true },
  )
  if (!ok) return
  deleteCategory(id)
  showToast('消しました')
}

async function removeInsuranceType(id: number, name: string): Promise<void> {
  const ok = await confirmDialog(`保険の種類「${name}」を消しますか？`, {
    okLabel: '消す',
    danger: true,
  })
  if (!ok) return
  deleteInsuranceType(id)
  showToast('消しました')
}

// ---- 振り分けルール（API-40〜API-42：作るのは CSV の取り込みのときだけ） ----
const ruleDialog = ref<number | null>(null)
const ruleForm = ref({ keyword: '', category_id: 0 })
const ruleError = ref('')

function openRule(id: number): void {
  const r = mockDb.categoryRules.find((x) => x.id === id)
  ruleForm.value = { keyword: r?.keyword ?? '', category_id: r?.category_id ?? 0 }
  ruleError.value = ''
  ruleDialog.value = id
}

function saveRule(): void {
  const keyword = ruleForm.value.keyword.trim()
  if (!keyword) {
    ruleError.value = 'キーワードを入力してください'
    return
  }
  if (mockDb.categoryRules.some((r) => r.keyword === keyword && r.id !== ruleDialog.value)) {
    ruleError.value = '同じキーワードのルールがすでにあります'
    return
  }
  const r = mockDb.categoryRules.find((x) => x.id === ruleDialog.value)
  if (r) Object.assign(r, { keyword, category_id: ruleForm.value.category_id })
  showToast('保存しました')
  ruleDialog.value = null
}

async function removeRule(): Promise<void> {
  const ok = await confirmDialog('この振り分けルールを消しますか？', {
    okLabel: '消す',
    danger: true,
  })
  if (!ok) return
  const index = mockDb.categoryRules.findIndex((x) => x.id === ruleDialog.value)
  if (index >= 0) mockDb.categoryRules.splice(index, 1)
  showToast('消しました')
  ruleDialog.value = null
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

  <!-- 費目 -->
  <template v-if="tab === 'categories'">
    <section v-for="group in categoryGroups" :key="group.kind" class="section">
      <h2 class="section-title">{{ group.label }}</h2>
      <ul class="list">
        <li v-for="(c, index) in group.items" :key="c.id" class="option-row">
          <span class="option-name">{{ c.name }}</span>
          <span class="option-buttons">
            <button
              type="button"
              :disabled="index === 0"
              :aria-label="`${c.name}を上へ`"
              @click="move(mockDb.categories, group.items, c.id, -1)"
            >
              ↑
            </button>
            <button
              type="button"
              :disabled="index === group.items.length - 1"
              :aria-label="`${c.name}を下へ`"
              @click="move(mockDb.categories, group.items, c.id, 1)"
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
            :disabled="index === 0"
            :aria-label="`${t.name}を上へ`"
            @click="move(mockDb.insuranceTypes, insuranceTypes, t.id, -1)"
          >
            ↑
          </button>
          <button
            type="button"
            :disabled="index === insuranceTypes.length - 1"
            :aria-label="`${t.name}を下へ`"
            @click="move(mockDb.insuranceTypes, insuranceTypes, t.id, 1)"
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
    <ul v-if="mockDb.categoryRules.length" class="list">
      <li v-for="r in mockDb.categoryRules" :key="r.id">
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
        <span v-if="nameError" class="field-error">{{ nameError }}</span>
      </div>
      <div class="form-buttons">
        <span />
        <button type="submit" class="primary">保存</button>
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
        <span v-if="ruleError" class="field-error">{{ ruleError }}</span>
      </div>
      <div class="field">
        <label for="rule-category">振り分ける費目</label>
        <select id="rule-category" v-model.number="ruleForm.category_id">
          <option v-for="c in expenseCategories()" :key="c.id" :value="c.id">{{ c.name }}</option>
        </select>
      </div>
      <div class="form-buttons">
        <button type="button" class="danger" @click="removeRule">削除</button>
        <button type="submit" class="primary">保存</button>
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
