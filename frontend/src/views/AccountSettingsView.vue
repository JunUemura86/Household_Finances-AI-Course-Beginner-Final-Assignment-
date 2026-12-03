<script setup lang="ts">
// SC-14 口座・カードの管理（設定）（F-14、F-15、D-4 3-4）
// 追加・編集は、一覧の上に重ねて表示する
// 入力の確かめはサーバーが行い、間違いは項目の横に出す（D-4 1-5）
import { onMounted, reactive, ref } from 'vue'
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
  <SettingsTabs />

  <p v-if="loading" class="sub-text">読み込み中…</p>
  <p v-else-if="loadError" class="field-error" role="alert">{{ loadError }}</p>

  <template v-else>
    <section class="section">
      <h2 class="section-title">口座</h2>
      <ul v-if="accounts.length" class="list">
        <li v-for="a in accounts" :key="a.id">
          <button type="button" class="list-row" @click="openAccount(a.id)">
            <span>{{ a.bank_name }} {{ a.label }}</span>
            <span class="sub-text">{{ memberName(a.member_id) }}</span>
          </button>
        </li>
      </ul>
      <p v-else class="sub-text">まだ口座はありません。「＋ 口座を追加」から登録してください。</p>
      <button type="button" class="add-row" @click="openAccount(null)">＋ 口座を追加</button>
    </section>

    <section class="section">
      <h2 class="section-title">カード</h2>
      <ul v-if="cards.length" class="list">
        <li v-for="c in cards" :key="c.id">
          <button type="button" class="list-row" @click="openCard(c.id)">
            <span class="row-main">
              <span>{{ c.label }}</span>
              <span class="sub-text">引き落とし：{{ accountLabel(c.debit_account_id) }}</span>
            </span>
            <span class="sub-text">{{ memberName(c.member_id) }}</span>
          </button>
        </li>
      </ul>
      <p v-else class="sub-text">
        まだカードはありません。「＋ カードを追加」から登録してください。
      </p>
      <button type="button" class="add-row" @click="openCard(null)">＋ カードを追加</button>
    </section>

    <p class="sub-text">
      口座番号・カード番号は登録しません。万一データが漏れても被害を小さくするためです。
    </p>
  </template>

  <BaseDialog
    v-if="accountDialog"
    :title="accountDialog.id ? '口座を編集' : '口座を追加'"
    @close="accountDialog = null"
  >
    <form novalidate @submit.prevent="saveAccount" @keydown.enter="preventImeEnter">
      <div class="field">
        <label for="ac-bank">銀行名</label>
        <input id="ac-bank" v-model="accountForm.bank_name" type="text" />
        <span v-if="accountErrors.bank_name" class="field-error">{{
          accountErrors.bank_name
        }}</span>
      </div>
      <div class="field">
        <label for="ac-label">呼び名</label>
        <input id="ac-label" v-model="accountForm.label" type="text" placeholder="例：給与口座" />
        <span v-if="accountErrors.label" class="field-error">{{ accountErrors.label }}</span>
      </div>
      <div class="field">
        <label for="ac-member">名義</label>
        <select id="ac-member" v-model.number="accountForm.member_id">
          <option :value="0" disabled>選ぶ</option>
          <option v-for="m in members" :key="m.id" :value="m.id">{{ m.name }}</option>
        </select>
        <span v-if="accountErrors.member_id" class="field-error">{{
          accountErrors.member_id
        }}</span>
      </div>
      <p v-if="accountErrors.form" class="field-error" role="alert">{{ accountErrors.form }}</p>
      <div class="form-buttons">
        <button
          v-if="accountDialog.id"
          type="button"
          class="danger"
          :disabled="sending"
          @click="removeAccount"
        >
          削除
        </button>
        <span v-else />
        <button type="submit" class="primary" :disabled="sending">保存</button>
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
        <label for="cd-company">カード会社</label>
        <select id="cd-company" v-model="cardForm.company">
          <option v-for="(label, key) in companyLabels" :key="key" :value="key">{{ label }}</option>
        </select>
        <span class="sub-text">今は楽天カードだけ CSV を読み込めます。</span>
        <span v-if="cardErrors.company" class="field-error">{{ cardErrors.company }}</span>
      </div>
      <div class="field">
        <label for="cd-label">呼び名</label>
        <input
          id="cd-label"
          v-model="cardForm.label"
          type="text"
          placeholder="例：夫の楽天カード"
        />
        <span v-if="cardErrors.label" class="field-error">{{ cardErrors.label }}</span>
      </div>
      <div class="field">
        <label for="cd-member">名義</label>
        <select id="cd-member" v-model.number="cardForm.member_id">
          <option :value="0" disabled>選ぶ</option>
          <option v-for="m in members" :key="m.id" :value="m.id">{{ m.name }}</option>
        </select>
        <span v-if="cardErrors.member_id" class="field-error">{{ cardErrors.member_id }}</span>
      </div>
      <div class="field">
        <label for="cd-debit">引き落とし口座</label>
        <select id="cd-debit" v-model.number="cardForm.debit_account_id">
          <option :value="0" disabled>選ぶ</option>
          <option v-for="a in accounts" :key="a.id" :value="a.id">
            {{ a.bank_name }} {{ a.label }}
          </option>
        </select>
        <span v-if="cardErrors.debit_account_id" class="field-error">{{
          cardErrors.debit_account_id
        }}</span>
      </div>
      <p v-if="cardErrors.form" class="field-error" role="alert">{{ cardErrors.form }}</p>
      <div class="form-buttons">
        <button
          v-if="cardDialog.id"
          type="button"
          class="danger"
          :disabled="sending"
          @click="removeCard"
        >
          削除
        </button>
        <span v-else />
        <button type="submit" class="primary" :disabled="sending">保存</button>
      </div>
    </form>
  </BaseDialog>
</template>

<style scoped>
.section {
  margin-bottom: 24px;
}

.section-title {
  margin: 0 0 8px;
  font-size: 16px;
}

.row-main {
  display: flex;
  flex-direction: column;
}

.add-row {
  margin-top: 8px;
  border-style: dashed;
}
</style>
