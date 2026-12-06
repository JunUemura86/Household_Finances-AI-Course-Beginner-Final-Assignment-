<script setup lang="ts">
// SC-14 口座・カードの管理（設定）（F-14、F-15、D-4 3-4）
// 追加・編集は、一覧の上に重ねて表示する
// 入力の確かめはサーバーが行い、間違いは項目の横に出す（D-4 1-5）
import { computed, onMounted, reactive, ref } from 'vue'
import {
  NAlert,
  NButton,
  NEmpty,
  NInput,
  NRadioButton,
  NRadioGroup,
  NSelect,
  NSpin,
  NTag,
} from 'naive-ui'
import AppIcon from '@/components/AppIcon.vue'
import BaseDialog from '@/components/BaseDialog.vue'
import SettingsTabs from '@/components/SettingsTabs.vue'
import { confirmDialog } from '@/components/useConfirm'
import { showToast } from '@/components/useToast'
import { asApiError } from '@/api/client'
import {
  createAccount,
  createCard,
  deleteAccount,
  deleteCard,
  fetchAccounts,
  fetchCards,
  fetchMembers,
  updateAccount,
  updateCard,
} from '@/api/settings'
import type { Account, Card, Member } from '@/types/models'
import { companyLabels, type Company } from '@/types/codes'
import { preventImeEnter } from '@/utils/ime'

// ---- 一覧の読み込み ----
const members = ref<Member[]>([])
const accounts = ref<Account[]>([])
const cards = ref<Card[]>([])
const loading = ref(true)
const loadError = ref('')

async function load(): Promise<void> {
  try {
    ;[members.value, accounts.value, cards.value] = await Promise.all([
      fetchMembers(),
      fetchAccounts(),
      fetchCards(),
    ])
    loadError.value = ''
  } catch (e) {
    loadError.value = asApiError(e).message
  } finally {
    loading.value = false
  }
}
onMounted(load)

function memberName(id: number): string {
  return members.value.find((m) => m.id === id)?.name ?? ''
}

/** 引き落とし口座の表示。消した（非表示にした）口座は一覧に来ないので、そう表示する */
function accountLabel(id: number): string {
  const a = accounts.value.find((x) => x.id === id)
  return a ? `${a.bank_name} ${a.label}` : '（消した口座）'
}

// 選択欄（NSelect）の選択肢。まだ選んでいない（0）ときは、画面で `|| null` を付けて渡し「選ぶ」の案内を出す
const companyOptions = Object.entries(companyLabels).map(([value, label]) => ({ label, value }))
const accountOptions = computed(() =>
  accounts.value.map((a) => ({ label: `${a.bank_name} ${a.label}`, value: a.id })),
)

// 保存・削除の途中は、ボタンを押せないようにする（二重に保存しないため）
const sending = ref(false)

/** 保存・削除を送り、うまくいったら一覧を読み込み直す。間違いは項目ごとのメッセージを返す */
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
    // 項目に結び付かないもの（サーバーにつながらないなど）は、フォームの下に出す
    return Object.keys(fields).length ? fields : { form: error.message }
  } finally {
    sending.value = false
  }
}

// ---- 口座 ----
const accountDialog = ref<{ id: number | null } | null>(null)
const accountForm = reactive({ bank_name: '', label: '', member_id: 0 })
const accountErrors = ref<Record<string, string>>({})

function openAccount(id: number | null): void {
  const a = accounts.value.find((x) => x.id === id)
  Object.assign(accountForm, {
    bank_name: a?.bank_name ?? '',
    label: a?.label ?? '',
    member_id: a?.member_id ?? 0,
  })
  accountErrors.value = {}
  accountDialog.value = { id }
}

async function saveAccount(): Promise<void> {
  const id = accountDialog.value?.id
  const input = { ...accountForm }
  const errors = await send(
    () => (id ? updateAccount(id, input) : createAccount(input)),
    '保存しました',
  )
  if (errors) accountErrors.value = errors
  else accountDialog.value = null
}

async function removeAccount(): Promise<void> {
  const id = accountDialog.value?.id
  if (!id) return
  const ok = await confirmDialog('この口座を消しますか？\nこれまでの収支や残高の記録は残ります。', {
    okLabel: '消す',
    danger: true,
  })
  if (!ok) return
  const errors = await send(() => deleteAccount(id), '消しました')
  if (errors) accountErrors.value = errors
  else accountDialog.value = null
}

// ---- カード ----
const cardDialog = ref<{ id: number | null } | null>(null)
const cardForm = reactive({
  label: '',
  member_id: 0,
  company: 'rakuten' as Company,
  debit_account_id: 0,
})
const cardErrors = ref<Record<string, string>>({})

function openCard(id: number | null): void {
  const c = cards.value.find((x) => x.id === id)
  Object.assign(cardForm, {
    label: c?.label ?? '',
    member_id: c?.member_id ?? 0,
    company: c?.company ?? 'rakuten',
    // 引き落とし口座を消していたら、選び直してもらう
    debit_account_id: accounts.value.some((a) => a.id === c?.debit_account_id)
      ? (c?.debit_account_id ?? 0)
      : 0,
  })
  cardErrors.value = {}
  cardDialog.value = { id }
}

async function saveCard(): Promise<void> {
  const id = cardDialog.value?.id
  const input = { ...cardForm }
  const errors = await send(() => (id ? updateCard(id, input) : createCard(input)), '保存しました')
  if (errors) cardErrors.value = errors
  else cardDialog.value = null
}

async function removeCard(): Promise<void> {
  const id = cardDialog.value?.id
  if (!id) return
  const ok = await confirmDialog('このカードを消しますか？\nこれまでに取り込んだ収支は残ります。', {
    okLabel: '消す',
    danger: true,
  })
  if (!ok) return
  const errors = await send(() => deleteCard(id), '消しました')
  if (errors) cardErrors.value = errors
  else cardDialog.value = null
}
</script>

<template>
  <div class="account-settings">
    <SettingsTabs />

    <div v-if="loading" class="loading">
      <NSpin size="small" />
      <span>読み込み中…</span>
    </div>
    <NAlert v-else-if="loadError" type="error" role="alert">{{ loadError }}</NAlert>

    <template v-else>
      <NAlert type="info" :show-icon="false" class="notice">
        口座番号・カード番号は登録しません。万一データが漏れても被害を小さくするためです。
      </NAlert>

      <div class="settings-grid">
        <!-- 口座 -->
        <section class="tile" aria-labelledby="accounts-title">
          <header class="tile-head">
            <span class="icon icon-blue" aria-hidden="true"><AppIcon name="bank" /></span>
            <h2 id="accounts-title" class="tile-title">口座</h2>
            <span class="chip">{{ accounts.length }}件</span>
          </header>
          <ul v-if="accounts.length" class="item-list">
            <li v-for="a in accounts" :key="a.id">
              <button type="button" class="item-row" @click="openAccount(a.id)">
                <span class="kind-box kind-bank" aria-hidden="true"><AppIcon name="bank" /></span>
                <span class="item-main">
                  <span class="item-name">{{ a.label }}</span>
                  <span class="item-sub">{{ a.bank_name }}</span>
                </span>
                <NTag v-if="memberName(a.member_id)" size="small" round :bordered="false">{{
                  memberName(a.member_id)
                }}</NTag>
                <AppIcon name="chevronRight" :size="18" class="chevron" />
              </button>
            </li>
          </ul>
          <NEmpty
            v-else
            size="small"
            description="まだ口座はありません。「口座を追加」から登録してください。"
            class="empty"
          />
          <NButton dashed size="large" class="add-row" @click="openAccount(null)">
            <template #icon><AppIcon name="plus" /></template>
            口座を追加
          </NButton>
        </section>

        <!-- カード -->
        <section class="tile" aria-labelledby="cards-title">
          <header class="tile-head">
            <span class="icon icon-red" aria-hidden="true"><AppIcon name="creditCard" /></span>
            <h2 id="cards-title" class="tile-title">カード</h2>
            <span class="chip">{{ cards.length }}件</span>
          </header>
          <ul v-if="cards.length" class="item-list">
            <li v-for="c in cards" :key="c.id">
              <button type="button" class="item-row" @click="openCard(c.id)">
                <span class="kind-box kind-card" aria-hidden="true"
                  ><AppIcon name="creditCard"
                /></span>
                <span class="item-main">
                  <span class="item-name">{{ c.label }}</span>
                  <span class="item-sub">引き落とし：{{ accountLabel(c.debit_account_id) }}</span>
                </span>
                <NTag v-if="memberName(c.member_id)" size="small" round :bordered="false">{{
                  memberName(c.member_id)
                }}</NTag>
                <AppIcon name="chevronRight" :size="18" class="chevron" />
              </button>
            </li>
          </ul>
          <NEmpty
            v-else
            size="small"
            description="まだカードはありません。「カードを追加」から登録してください。"
            class="empty"
          />
          <NButton dashed size="large" class="add-row" @click="openCard(null)">
            <template #icon><AppIcon name="plus" /></template>
            カードを追加
          </NButton>
        </section>
      </div>
    </template>

    <BaseDialog
      v-if="accountDialog"
      :title="accountDialog.id ? '口座を編集' : '口座を追加'"
      @close="accountDialog = null"
    >
      <form novalidate @submit.prevent="saveAccount" @keydown.enter="preventImeEnter">
        <div class="field">
          <label for="ac-bank">銀行名</label>
          <NInput
            v-model:value="accountForm.bank_name"
            size="large"
            :status="accountErrors.bank_name ? 'error' : undefined"
            :input-props="{ id: 'ac-bank' }"
          />
          <span v-if="accountErrors.bank_name" class="field-error">{{
            accountErrors.bank_name
          }}</span>
        </div>
        <div class="field">
          <label for="ac-label">呼び名</label>
          <NInput
            v-model:value="accountForm.label"
            size="large"
            placeholder="例：給与口座"
            :status="accountErrors.label ? 'error' : undefined"
            :input-props="{ id: 'ac-label' }"
          />
          <span v-if="accountErrors.label" class="field-error">{{ accountErrors.label }}</span>
        </div>
        <div class="field">
          <span id="ac-member-label" class="field-label">名義</span>
          <NRadioGroup
            :value="accountForm.member_id || null"
            size="large"
            class="wide-radio"
            aria-labelledby="ac-member-label"
            @update:value="(v: number) => (accountForm.member_id = v)"
          >
            <NRadioButton v-for="m in members" :key="m.id" :value="m.id">{{ m.name }}</NRadioButton>
          </NRadioGroup>
          <span v-if="accountErrors.member_id" class="field-error">{{
            accountErrors.member_id
          }}</span>
        </div>
        <NAlert v-if="accountErrors.form" type="error" role="alert">{{
          accountErrors.form
        }}</NAlert>
        <div class="form-buttons">
          <NButton
            v-if="accountDialog.id"
            type="error"
            secondary
            size="large"
            :disabled="sending"
            @click="removeAccount"
          >
            削除
          </NButton>
          <span v-else />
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

    <BaseDialog
      v-if="cardDialog"
      :title="cardDialog.id ? 'カードを編集' : 'カードを追加'"
      @close="cardDialog = null"
    >
      <form novalidate @submit.prevent="saveCard" @keydown.enter="preventImeEnter">
        <div class="field">
          <span id="cd-company-label" class="field-label">カード会社</span>
          <NSelect
            v-model:value="cardForm.company"
            :options="companyOptions"
            size="large"
            :status="cardErrors.company ? 'error' : undefined"
            aria-labelledby="cd-company-label"
          />
          <span class="sub-text">今は楽天カードだけ CSV を読み込めます。</span>
          <span v-if="cardErrors.company" class="field-error">{{ cardErrors.company }}</span>
        </div>
        <div class="field">
          <label for="cd-label">呼び名</label>
          <NInput
            v-model:value="cardForm.label"
            size="large"
            placeholder="例：夫の楽天カード"
            :status="cardErrors.label ? 'error' : undefined"
            :input-props="{ id: 'cd-label' }"
          />
          <span v-if="cardErrors.label" class="field-error">{{ cardErrors.label }}</span>
        </div>
        <div class="field">
          <span id="cd-member-label" class="field-label">名義</span>
          <NRadioGroup
            :value="cardForm.member_id || null"
            size="large"
            class="wide-radio"
            aria-labelledby="cd-member-label"
            @update:value="(v: number) => (cardForm.member_id = v)"
          >
            <NRadioButton v-for="m in members" :key="m.id" :value="m.id">{{ m.name }}</NRadioButton>
          </NRadioGroup>
          <span v-if="cardErrors.member_id" class="field-error">{{ cardErrors.member_id }}</span>
        </div>
        <div class="field">
          <span id="cd-debit-label" class="field-label">引き落とし口座</span>
          <NSelect
            :value="cardForm.debit_account_id || null"
            :options="accountOptions"
            size="large"
            placeholder="選ぶ"
            :status="cardErrors.debit_account_id ? 'error' : undefined"
            aria-labelledby="cd-debit-label"
            @update:value="(v: number | null) => (cardForm.debit_account_id = v ?? 0)"
          />
          <span v-if="cardErrors.debit_account_id" class="field-error">{{
            cardErrors.debit_account_id
          }}</span>
        </div>
        <NAlert v-if="cardErrors.form" type="error" role="alert">{{ cardErrors.form }}</NAlert>
        <div class="form-buttons">
          <NButton
            v-if="cardDialog.id"
            type="error"
            secondary
            size="large"
            :disabled="sending"
            @click="removeCard"
          >
            削除
          </NButton>
          <span v-else />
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
.loading {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 8px;
  padding: 32px;
  color: var(--color-sub);
}

.notice {
  margin-bottom: 16px;
  font-size: 14px;
}

/* PC では、口座とカードを左右に並べる */
.settings-grid {
  display: grid;
  gap: 16px;
}

@media (min-width: 1024px) {
  .settings-grid {
    grid-template-columns: 1fr 1fr;
    align-items: start;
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

.icon,
.kind-box {
  display: inline-flex;
  flex: none;
  align-items: center;
  justify-content: center;
  border-radius: 10px;
}

.icon {
  width: 34px;
  height: 34px;
}

.icon-blue,
.kind-bank {
  background: var(--color-primary-light);
  color: var(--color-primary);
}

.icon-red,
.kind-card {
  background: #fdecec;
  color: #c62828;
}

.empty {
  padding: 12px 0;
}

/* ---- 口座・カードの行 ---- */
.item-list {
  margin: 0 0 12px;
  padding: 0;
  list-style: none;
  border: 1px solid #e6eaf0;
  border-radius: 10px;
  overflow: hidden;
}

.item-list > li {
  border-bottom: 1px solid #eef1f5;
}

.item-list > li:last-child {
  border-bottom: none;
}

.item-row {
  display: flex;
  align-items: center;
  gap: 12px;
  width: 100%;
  min-height: 60px;
  padding: 8px 12px;
  border: none;
  border-radius: 0;
  background: none;
  color: inherit;
  text-align: left;
}

.item-row:hover {
  background: #f8fafc;
}

.kind-box {
  width: 38px;
  height: 38px;
}

.item-main {
  display: flex;
  flex: 1;
  flex-direction: column;
  min-width: 0;
}

.item-name {
  overflow: hidden;
  font-weight: 600;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.item-sub {
  overflow: hidden;
  color: var(--color-sub);
  font-size: 13px;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.chevron {
  color: #a8b3c0;
}

.add-row {
  align-self: flex-start;
}

/* ---- 入力の枠 ---- */
.wide-radio {
  display: flex;
}

.wide-radio :deep(.n-radio-button) {
  flex: 1;
  text-align: center;
}

.save-button {
  min-width: 120px;
}
</style>
