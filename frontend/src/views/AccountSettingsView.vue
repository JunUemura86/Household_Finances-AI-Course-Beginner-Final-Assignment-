<script setup lang="ts">
// SC-14 口座・カードの管理（設定）（F-14、F-15）
// 追加・編集は、一覧の上に重ねて表示する
import { reactive, ref } from 'vue'
import BaseDialog from '@/components/BaseDialog.vue'
import SettingsTabs from '@/components/SettingsTabs.vue'
import { confirmDialog } from '@/components/useConfirm'
import { showToast } from '@/components/useToast'
import { mockDb, nextId } from '@/mock/data'
import {
  accountLabel,
  activeAccounts,
  activeCards,
  deleteAccount,
  deleteCard,
  memberName,
} from '@/mock/api'
import { companyLabels, type Company } from '@/types/codes'
import { preventImeEnter } from '@/utils/ime'

// ---- 口座 ----
const accountDialog = ref<{ id: number | null } | null>(null)
const accountForm = reactive({ bank_name: '', label: '', member_id: 0 })
const accountErrors = ref<Record<string, string>>({})

function openAccount(id: number | null): void {
  const a = mockDb.accounts.find((x) => x.id === id)
  Object.assign(accountForm, {
    bank_name: a?.bank_name ?? '',
    label: a?.label ?? '',
    member_id: a?.member_id ?? 0,
  })
  accountErrors.value = {}
  accountDialog.value = { id }
}

function saveAccount(): void {
  const e: Record<string, string> = {}
  if (!accountForm.bank_name.trim()) e.bank = '銀行名を入力してください'
  if (!accountForm.label.trim()) e.label = '呼び名を入力してください'
  if (accountForm.member_id === 0) e.member = '名義を選んでください'
  accountErrors.value = e
  if (Object.keys(e).length) return
  const data = {
    bank_name: accountForm.bank_name.trim(),
    label: accountForm.label.trim(),
    member_id: accountForm.member_id,
  }
  const target = mockDb.accounts.find((x) => x.id === accountDialog.value?.id)
  if (target) Object.assign(target, data)
  else mockDb.accounts.push({ id: nextId(mockDb.accounts), is_active: true, ...data })
  showToast('保存しました')
  accountDialog.value = null
}

async function removeAccount(): Promise<void> {
  const id = accountDialog.value?.id
  if (!id) return
  const ok = await confirmDialog('この口座を消しますか？\nこれまでの収支や残高の記録は残ります。', {
    okLabel: '消す',
    danger: true,
  })
  if (!ok) return
  deleteAccount(id)
  showToast('消しました')
  accountDialog.value = null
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
  const c = mockDb.cards.find((x) => x.id === id)
  Object.assign(cardForm, {
    label: c?.label ?? '',
    member_id: c?.member_id ?? 0,
    company: c?.company ?? 'rakuten',
    debit_account_id: c?.debit_account_id ?? 0,
  })
  cardErrors.value = {}
  cardDialog.value = { id }
}

function saveCard(): void {
  const e: Record<string, string> = {}
  if (!cardForm.label.trim()) e.label = '呼び名を入力してください'
  if (cardForm.member_id === 0) e.member = '名義を選んでください'
  if (cardForm.debit_account_id === 0) e.debit = '引き落とし口座を選んでください'
  cardErrors.value = e
  if (Object.keys(e).length) return
  const data = {
    label: cardForm.label.trim(),
    member_id: cardForm.member_id,
    company: cardForm.company,
    debit_account_id: cardForm.debit_account_id,
  }
  const target = mockDb.cards.find((x) => x.id === cardDialog.value?.id)
  if (target) Object.assign(target, data)
  else mockDb.cards.push({ id: nextId(mockDb.cards), is_active: true, ...data })
  showToast('保存しました')
  cardDialog.value = null
}

async function removeCard(): Promise<void> {
  const id = cardDialog.value?.id
  if (!id) return
  const ok = await confirmDialog('このカードを消しますか？\nこれまでに取り込んだ収支は残ります。', {
    okLabel: '消す',
    danger: true,
  })
  if (!ok) return
  deleteCard(id)
  showToast('消しました')
  cardDialog.value = null
}
</script>

<template>
  <SettingsTabs />

  <section class="section">
    <h2 class="section-title">口座</h2>
    <ul class="list">
      <li v-for="a in activeAccounts()" :key="a.id">
        <button type="button" class="list-row" @click="openAccount(a.id)">
          <span>{{ a.bank_name }} {{ a.label }}</span>
          <span class="sub-text">{{ memberName(a.member_id) }}</span>
        </button>
      </li>
    </ul>
    <button type="button" class="add-row" @click="openAccount(null)">＋ 口座を追加</button>
  </section>

  <section class="section">
    <h2 class="section-title">カード</h2>
    <ul class="list">
      <li v-for="c in activeCards()" :key="c.id">
        <button type="button" class="list-row" @click="openCard(c.id)">
          <span class="row-main">
            <span>{{ c.label }}</span>
            <span class="sub-text">引き落とし：{{ accountLabel(c.debit_account_id) }}</span>
          </span>
          <span class="sub-text">{{ memberName(c.member_id) }}</span>
        </button>
      </li>
    </ul>
    <button type="button" class="add-row" @click="openCard(null)">＋ カードを追加</button>
  </section>

  <p class="sub-text">
    口座番号・カード番号は登録しません。万一データが漏れても被害を小さくするためです。
  </p>

  <BaseDialog
    v-if="accountDialog"
    :title="accountDialog.id ? '口座を編集' : '口座を追加'"
    @close="accountDialog = null"
  >
    <form novalidate @submit.prevent="saveAccount" @keydown.enter="preventImeEnter">
      <div class="field">
        <label for="ac-bank">銀行名</label>
        <input id="ac-bank" v-model="accountForm.bank_name" type="text" />
        <span v-if="accountErrors.bank" class="field-error">{{ accountErrors.bank }}</span>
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
          <option v-for="m in mockDb.members" :key="m.id" :value="m.id">{{ m.name }}</option>
        </select>
        <span v-if="accountErrors.member" class="field-error">{{ accountErrors.member }}</span>
      </div>
      <div class="form-buttons">
        <button v-if="accountDialog.id" type="button" class="danger" @click="removeAccount">
          削除
        </button>
        <span v-else />
        <button type="submit" class="primary">保存</button>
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
          <option v-for="m in mockDb.members" :key="m.id" :value="m.id">{{ m.name }}</option>
        </select>
        <span v-if="cardErrors.member" class="field-error">{{ cardErrors.member }}</span>
      </div>
      <div class="field">
        <label for="cd-debit">引き落とし口座</label>
        <select id="cd-debit" v-model.number="cardForm.debit_account_id">
          <option :value="0" disabled>選ぶ</option>
          <option v-for="a in activeAccounts()" :key="a.id" :value="a.id">
            {{ a.bank_name }} {{ a.label }}
          </option>
        </select>
        <span v-if="cardErrors.debit" class="field-error">{{ cardErrors.debit }}</span>
      </div>
      <div class="form-buttons">
        <button v-if="cardDialog.id" type="button" class="danger" @click="removeCard">削除</button>
        <span v-else />
        <button type="submit" class="primary">保存</button>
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
