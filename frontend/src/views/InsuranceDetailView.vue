<script setup lang="ts">
// SC-10 保険の詳細・登録・編集（別の画面）（F-19〜F-21）
// [編集] を押すと、同じ画面が入力欄に切り替わる。新しく登録するときは、最初から入力欄の形で開く
import { computed, reactive, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import HelpButton from '@/components/HelpButton.vue'
import { vHalfWidthNumber } from '@/components/halfWidthNumber'
import { confirmDialog } from '@/components/useConfirm'
import { showToast } from '@/components/useToast'
import { mockDb, nextId } from '@/mock/data'
import {
  activeAccounts,
  activeCards,
  activeInsuranceTypes,
  insurancePaymentLabel,
  insuranceTypeName,
  memberName,
  monthlyPremium,
  premiumText,
  syncInsuranceRecurring,
} from '@/mock/api'
import type { Insurance, InsuranceCoverage } from '@/types/models'
import { daysUntil } from '@/utils/date'
import { formatDate, formatYen } from '@/utils/format'
import { preventImeEnter } from '@/utils/ime'
import { parseInteger, toHalfWidthNumber } from '@/utils/number'

const route = useRoute()
const router = useRouter()

const isNew = route.path === '/insurances/new'
const insurance = computed(() => mockDb.insurances.find((x) => x.id === Number(route.params.id)))
const editing = ref(isNew)

// ---- 表示 ----

function dateWithDays(date: string | null): string {
  if (!date) return 'なし'
  const days = daysUntil(date)
  return days >= 0 ? `${formatDate(date)}（あと${days}日）` : formatDate(date)
}
const isSoon = (date: string | null) =>
  date !== null && daysUntil(date) >= 0 && daysUntil(date) <= 30

function coverageAmount(c: InsuranceCoverage): string {
  const parts = [c.amount !== null ? formatYen(c.amount) : '', c.unit, c.note].filter(Boolean)
  return parts.join('・')
}

// ---- PDF（F-20） ----

const MAX_PDF_SIZE = 10 * 1024 * 1024 // 1ファイル10MB まで（NF-22）
const pdfError = ref('')

function addPdf(event: Event): void {
  const input = event.target as HTMLInputElement
  const file = input.files?.[0]
  input.value = ''
  if (!file || !insurance.value) return
  if (file.type !== 'application/pdf' && !file.name.toLowerCase().endsWith('.pdf')) {
    pdfError.value = 'PDF のファイルを選んでください'
    return
  }
  if (file.size > MAX_PDF_SIZE) {
    pdfError.value = '10MB を超える PDF は保存できません'
    return
  }
  pdfError.value = ''
  insurance.value.pdfs.push({
    id: nextId(mockDb.insurances.flatMap((x) => x.pdfs)),
    file_name: file.name,
    file_size: file.size,
  })
  showToast('PDF を保存しました（モックなので開き直すと消えます）')
}

function openPdf(): void {
  // 本番では、新しいタブで PDF を開く（API-49）
  showToast('モックなので PDF は開けません。本番では新しいタブで開きます')
}

async function removePdf(pdfId: number, fileName: string): Promise<void> {
  if (!insurance.value) return
  const ok = await confirmDialog(`「${fileName}」を消しますか？`, { okLabel: '消す', danger: true })
  if (!ok) return
  const list = insurance.value.pdfs
  list.splice(
    list.findIndex((p) => p.id === pdfId),
    1,
  )
  showToast('消しました')
}

const sizeText = (bytes: number) =>
  bytes >= 1024 * 1024 ? `${(bytes / 1024 / 1024).toFixed(1)}MB` : `${Math.ceil(bytes / 1024)}KB`

// ---- 登録・編集 ----

interface CoverageRow {
  name: string
  amountText: string
  unit: string
  note: string
}

const form = reactive({
  insurance_type_id: 0,
  company: '',
  product_name: '',
  contractor_member_id: 0,
  insured_name: '',
  beneficiary_name: '',
  purpose: '',
  coverage_period: '',
  start_date: '',
  renewal_date: '',
  maturity_date: '',
  premiumText: '',
  premium_cycle_months: 1,
  payment: '',
  payDayText: '',
  memo: '',
  is_active: true,
  coverages: [] as CoverageRow[],
})
const errors = ref<Record<string, string>>({})

function loadForm(): void {
  const ins = insurance.value
  Object.assign(form, {
    insurance_type_id: ins?.insurance_type_id ?? 0,
    company: ins?.company ?? '',
    product_name: ins?.product_name ?? '',
    contractor_member_id: ins?.contractor_member_id ?? 0,
    insured_name: ins?.insured_name ?? '',
    beneficiary_name: ins?.beneficiary_name ?? '',
    purpose: ins?.purpose ?? '',
    coverage_period: ins?.coverage_period ?? '',
    start_date: ins?.start_date ?? '',
    renewal_date: ins?.renewal_date ?? '',
    maturity_date: ins?.maturity_date ?? '',
    premiumText: ins ? String(ins.premium) : '',
    premium_cycle_months: ins?.premium_cycle_months ?? 1,
    payment: ins?.payment_card_id
      ? `card:${ins.payment_card_id}`
      : ins?.payment_account_id
        ? `account:${ins.payment_account_id}`
        : '',
    payDayText: ins?.pay_day ? String(ins.pay_day) : '',
    memo: ins?.memo ?? '',
    is_active: ins?.is_active ?? true,
    coverages:
      ins?.coverages.map((c) => ({
        name: c.name,
        amountText: c.amount === null ? '' : String(c.amount),
        unit: c.unit,
        note: c.note,
      })) ?? [],
  })
  errors.value = {}
}
loadForm()

const isLumpSum = computed(() => form.premium_cycle_months === 0)
const isAccount = computed(() => form.payment.startsWith('account:'))

function startEdit(): void {
  loadForm()
  editing.value = true
}

function cancelEdit(): void {
  if (isNew) void router.push('/insurances')
  else editing.value = false
}

function addCoverage(): void {
  form.coverages.push({ name: '', amountText: '', unit: '', note: '' })
}

function validate(): boolean {
  const e: Record<string, string> = {}
  if (form.insurance_type_id === 0) e.type = '種類を選んでください'
  if (!form.company.trim()) e.company = '保険会社を入力してください'
  if (!form.product_name.trim()) e.product = '商品名を入力してください'
  if (form.contractor_member_id === 0) e.contractor = '契約者を選んでください'
  if (!form.insured_name.trim()) e.insured = '被保険者を入力してください'
  if (!form.purpose.trim()) e.purpose = '加入目的を入力してください'
  if (!form.start_date) e.start = '契約日を入力してください'
  if ((parseInteger(form.premiumText) ?? -1) < 0) e.premium = '保険料を数字で入力してください'
  if (!isLumpSum.value) {
    if (!form.payment) e.payment = '支払いを1つ選んでください'
    const day = parseInteger(form.payDayText) ?? 0
    if (isAccount.value && (day < 1 || day > 31))
      e.payDay = '口座から払うときは、引き落とし日を 1〜31 で入力してください'
  }
  form.coverages.forEach((c, i) => {
    if (!c.name.trim()) e[`coverage-${i}`] = '保障の名前を入力してください'
    else if (toHalfWidthNumber(c.amountText) !== '' && parseInteger(c.amountText) === null)
      e[`coverage-${i}`] = '金額は数字で入力してください'
  })
  errors.value = e
  return Object.keys(e).length === 0
}

function save(): void {
  if (!validate()) return
  const [type, id] = form.payment.split(':')
  const data: Omit<Insurance, 'id' | 'pdfs'> = {
    insurance_type_id: form.insurance_type_id,
    company: form.company.trim(),
    product_name: form.product_name.trim(),
    contractor_member_id: form.contractor_member_id,
    insured_name: form.insured_name.trim(),
    beneficiary_name: form.beneficiary_name.trim(),
    purpose: form.purpose.trim(),
    coverage_period: form.coverage_period.trim(),
    start_date: form.start_date,
    renewal_date: form.renewal_date || null,
    maturity_date: form.maturity_date || null,
    premium: parseInteger(form.premiumText) ?? 0,
    premium_cycle_months: form.premium_cycle_months,
    pay_day: !isLumpSum.value && type === 'account' ? parseInteger(form.payDayText) : null,
    payment_account_id: !isLumpSum.value && type === 'account' ? Number(id) : null,
    payment_card_id: !isLumpSum.value && type === 'card' ? Number(id) : null,
    memo: form.memo.trim(),
    is_active: form.is_active,
    coverages: form.coverages.map((c) => ({
      name: c.name.trim(),
      amount: parseInteger(c.amountText),
      unit: c.unit.trim(),
      note: c.note.trim(),
    })),
  }
  let target = insurance.value
  if (target) {
    Object.assign(target, data)
  } else {
    target = { id: nextId(mockDb.insurances), pdfs: [], ...data }
    mockDb.insurances.push(target)
  }
  // 口座から払う保険は、固定費にも自動で登録する（F-07）
  syncInsuranceRecurring(target)
  showToast('保存しました')
  editing.value = false
  if (isNew) void router.replace(`/insurances/${target.id}`)
}

async function remove(): Promise<void> {
  const ins = insurance.value
  if (!ins) return
  const ok = await confirmDialog(
    `「${ins.product_name}」を消しますか？\n保障内容と PDF も一緒に消えます。解約・満期のときは、消さずに「加入中」のチェックを外してください。`,
    { okLabel: '消す', danger: true },
  )
  if (!ok) return
  const recurringIndex = mockDb.recurrings.findIndex((r) => r.insurance_id === ins.id)
  if (recurringIndex >= 0) mockDb.recurrings.splice(recurringIndex, 1)
  mockDb.insurances.splice(mockDb.insurances.indexOf(ins), 1)
  showToast('消しました')
  void router.push('/insurances')
}
</script>

<template>
  <RouterLink to="/insurances" class="back-link">← 保険一覧へ戻る</RouterLink>

  <!-- 見つからないとき -->
  <div v-if="!isNew && !insurance" class="card">この保険は見つかりません。</div>

  <!-- 詳細の表示 -->
  <template v-else-if="!editing && insurance">
    <div class="detail-header">
      <h2 class="detail-title">
        {{ insurance.product_name }}
        <span v-if="!insurance.is_active" class="badge ended">解約・満期</span>
      </h2>
      <button type="button" @click="startEdit">編集</button>
    </div>

    <section class="card section">
      <dl class="detail">
        <dt>種類</dt>
        <dd>{{ insuranceTypeName(insurance.insurance_type_id) }}</dd>
        <dt>保険会社</dt>
        <dd>{{ insurance.company }}</dd>
        <dt>契約者<HelpButton term="contractor" /></dt>
        <dd>{{ memberName(insurance.contractor_member_id) }}</dd>
        <dt>被保険者<HelpButton term="insured" /></dt>
        <dd>{{ insurance.insured_name }}</dd>
        <dt>受取人<HelpButton term="beneficiary" /></dt>
        <dd>{{ insurance.beneficiary_name || 'なし' }}</dd>
      </dl>
    </section>

    <section class="card section">
      <h3 class="section-title">加入目的</h3>
      <p class="purpose">{{ insurance.purpose }}</p>
    </section>

    <section class="card section">
      <h3 class="section-title">保障内容</h3>
      <ul v-if="insurance.coverages.length" class="coverages">
        <li v-for="(c, i) in insurance.coverages" :key="i">
          <span>{{ c.name }}</span>
          <span>{{ coverageAmount(c) }}</span>
        </li>
      </ul>
      <p v-else class="sub-text">まだ登録していません。</p>
      <dl class="detail">
        <dt>保障期間<HelpButton term="coverage_period" /></dt>
        <dd>{{ insurance.coverage_period || 'なし' }}</dd>
      </dl>
    </section>

    <section class="card section">
      <dl class="detail">
        <dt>保険料</dt>
        <dd>
          {{ premiumText(insurance) }}
          <span v-if="insurance.premium_cycle_months > 1" class="sub-text"
            >（月あたり {{ formatYen(monthlyPremium(insurance)) }}）</span
          >
        </dd>
        <dt>支払い</dt>
        <dd>{{ insurancePaymentLabel(insurance) }}</dd>
        <dt>契約日</dt>
        <dd>{{ formatDate(insurance.start_date) }}</dd>
        <dt>次の更新日<HelpButton term="renewal_date" /></dt>
        <dd :class="{ soon: isSoon(insurance.renewal_date) }">
          {{ dateWithDays(insurance.renewal_date) }}
        </dd>
        <dt>満期日<HelpButton term="maturity_date" /></dt>
        <dd :class="{ soon: isSoon(insurance.maturity_date) }">
          {{ dateWithDays(insurance.maturity_date) }}
        </dd>
        <template v-if="insurance.memo">
          <dt>メモ</dt>
          <dd>{{ insurance.memo }}</dd>
        </template>
      </dl>
    </section>

    <section class="card section">
      <h3 class="section-title">書類（PDF）</h3>
      <ul v-if="insurance.pdfs.length" class="pdfs">
        <li v-for="p in insurance.pdfs" :key="p.id">
          <span
            >{{ p.file_name }} <span class="sub-text">{{ sizeText(p.file_size) }}</span></span
          >
          <span class="pdf-buttons">
            <button type="button" @click="openPdf">開く ↗</button>
            <button
              type="button"
              class="icon-button"
              :aria-label="`${p.file_name}を消す`"
              @click="removePdf(p.id, p.file_name)"
            >
              ✕
            </button>
          </span>
        </li>
      </ul>
      <p v-else class="sub-text">まだ PDF はありません。</p>
      <label class="button add-pdf">
        ＋ PDF を追加
        <input type="file" accept="application/pdf,.pdf" class="visually-hidden" @change="addPdf" />
      </label>
      <p class="sub-text">1ファイル 10MB まで</p>
      <p v-if="pdfError" class="field-error">{{ pdfError }}</p>
    </section>
  </template>

  <!-- 登録・編集の入力欄 -->
  <form v-else class="card" novalidate @submit.prevent="save" @keydown.enter="preventImeEnter">
    <h2 class="detail-title">{{ isNew ? '保険を登録' : '保険を編集' }}</h2>

    <div class="field">
      <label for="ins-type">種類</label>
      <select id="ins-type" v-model.number="form.insurance_type_id">
        <option :value="0" disabled>選ぶ</option>
        <option v-for="t in activeInsuranceTypes()" :key="t.id" :value="t.id">{{ t.name }}</option>
      </select>
      <span v-if="errors.type" class="field-error">{{ errors.type }}</span>
    </div>

    <div class="field">
      <label for="ins-company">保険会社</label>
      <input id="ins-company" v-model="form.company" type="text" />
      <span v-if="errors.company" class="field-error">{{ errors.company }}</span>
    </div>

    <div class="field">
      <label for="ins-product">商品名</label>
      <input id="ins-product" v-model="form.product_name" type="text" />
      <span v-if="errors.product" class="field-error">{{ errors.product }}</span>
    </div>

    <div class="field">
      <span class="field-label"
        ><label for="ins-contractor">契約者</label><HelpButton term="contractor"
      /></span>
      <select id="ins-contractor" v-model.number="form.contractor_member_id">
        <option :value="0" disabled>選ぶ</option>
        <option v-for="m in mockDb.members" :key="m.id" :value="m.id">{{ m.name }}</option>
      </select>
      <span v-if="errors.contractor" class="field-error">{{ errors.contractor }}</span>
    </div>

    <div class="field">
      <span class="field-label"
        ><label for="ins-insured">被保険者</label><HelpButton term="insured"
      /></span>
      <input id="ins-insured" v-model="form.insured_name" type="text" placeholder="例：長男" />
      <span v-if="errors.insured" class="field-error">{{ errors.insured }}</span>
    </div>

    <div class="field">
      <span class="field-label"
        ><label for="ins-beneficiary">受取人</label><HelpButton term="beneficiary"
      /></span>
      <input id="ins-beneficiary" v-model="form.beneficiary_name" type="text" />
    </div>

    <div class="field">
      <label for="ins-purpose">加入目的</label>
      <textarea id="ins-purpose" v-model="form.purpose" rows="3" />
      <span v-if="errors.purpose" class="field-error">{{ errors.purpose }}</span>
    </div>

    <div class="field">
      <span class="field-label">保障内容</span>
      <div v-for="(c, i) in form.coverages" :key="i" class="coverage-row">
        <input
          v-model="c.name"
          type="text"
          placeholder="保障の名前（例：入院給付金）"
          :aria-label="`保障${i + 1}の名前`"
        />
        <div class="coverage-sub">
          <input
            v-model="c.amountText"
            v-half-width-number
            type="text"
            inputmode="numeric"
            placeholder="金額（円）"
            :aria-label="`保障${i + 1}の金額`"
          />
          <input
            v-model="c.unit"
            type="text"
            placeholder="単位（例：1日あたり）"
            :aria-label="`保障${i + 1}の単位`"
          />
          <input
            v-model="c.note"
            type="text"
            placeholder="補足（例：60日まで）"
            :aria-label="`保障${i + 1}の補足`"
          />
          <button
            type="button"
            class="icon-button"
            :aria-label="`保障${i + 1}を外す`"
            @click="form.coverages.splice(i, 1)"
          >
            ✕
          </button>
        </div>
        <span v-if="errors[`coverage-${i}`]" class="field-error">{{
          errors[`coverage-${i}`]
        }}</span>
      </div>
      <button type="button" class="add-row" @click="addCoverage">＋ 保障を追加</button>
    </div>

    <div class="field">
      <span class="field-label"
        ><label for="ins-period">保障期間</label><HelpButton term="coverage_period"
      /></span>
      <input
        id="ins-period"
        v-model="form.coverage_period"
        type="text"
        placeholder="例：終身、65歳まで、10年"
      />
    </div>

    <div class="field">
      <label for="ins-start">契約日</label>
      <input id="ins-start" v-model="form.start_date" type="date" />
      <span v-if="errors.start" class="field-error">{{ errors.start }}</span>
    </div>

    <div class="field">
      <span class="field-label"
        ><label for="ins-renewal">次の更新日（更新がある保険だけ）</label
        ><HelpButton term="renewal_date"
      /></span>
      <input id="ins-renewal" v-model="form.renewal_date" type="date" />
    </div>

    <div class="field">
      <span class="field-label"
        ><label for="ins-maturity">満期日（満期がある保険だけ）</label
        ><HelpButton term="maturity_date"
      /></span>
      <input id="ins-maturity" v-model="form.maturity_date" type="date" />
    </div>

    <div class="field">
      <label for="ins-premium">保険料（1回に払う金額）</label>
      <div class="inline">
        <input
          id="ins-premium"
          v-model="form.premiumText"
          v-half-width-number
          type="text"
          inputmode="numeric"
        />
        <span>円</span>
        <select v-model.number="form.premium_cycle_months" aria-label="払い込みの周期">
          <option :value="1">毎月</option>
          <option :value="12">毎年</option>
          <option :value="0">一括払い済み</option>
        </select>
      </div>
      <span v-if="errors.premium" class="field-error">{{ errors.premium }}</span>
    </div>

    <template v-if="!isLumpSum">
      <div class="field">
        <label for="ins-payment">支払い</label>
        <select id="ins-payment" v-model="form.payment">
          <option value="" disabled>口座・カードから選ぶ</option>
          <optgroup label="口座（固定費にも自動で登録されます）">
            <option v-for="a in activeAccounts()" :key="a.id" :value="`account:${a.id}`">
              {{ a.bank_name }} {{ a.label }}
            </option>
          </optgroup>
          <optgroup label="カード（CSV の取り込みで記録されます）">
            <option v-for="c in activeCards()" :key="c.id" :value="`card:${c.id}`">
              {{ c.label }}
            </option>
          </optgroup>
        </select>
        <span v-if="errors.payment" class="field-error">{{ errors.payment }}</span>
      </div>

      <div v-if="isAccount" class="field">
        <label for="ins-payday">引き落とし日</label>
        <div class="inline">
          <input
            id="ins-payday"
            v-model="form.payDayText"
            v-half-width-number
            type="text"
            inputmode="numeric"
            class="short"
          />
          <span>日</span>
        </div>
        <span class="sub-text">この日に、固定費として収支に自動で記録されます。</span>
        <span v-if="errors.payDay" class="field-error">{{ errors.payDay }}</span>
      </div>
    </template>

    <div class="field">
      <label for="ins-memo">メモ</label>
      <textarea id="ins-memo" v-model="form.memo" rows="2" />
    </div>

    <label class="check">
      <input v-model="form.is_active" type="checkbox" />
      加入中（解約・満期を迎えたらチェックを外す）
    </label>

    <div class="form-buttons">
      <button v-if="!isNew" type="button" class="danger" @click="remove">削除</button>
      <span v-else />
      <span class="right-buttons">
        <button type="button" @click="cancelEdit">やめる</button>
        <button type="submit" class="primary">保存</button>
      </span>
    </div>
  </form>
</template>

<style scoped>
.back-link {
  display: inline-flex;
  align-items: center;
  min-height: 44px;
  margin-bottom: 8px;
}

.detail-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  margin-bottom: 12px;
}

.detail-title {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
  margin: 0 0 12px;
  font-size: 20px;
}

.detail-header .detail-title {
  margin: 0;
}

.badge.ended {
  background: var(--color-bg);
  color: var(--color-sub);
}

.section {
  margin-bottom: 12px;
}

.section-title {
  margin: 0 0 8px;
  font-size: 16px;
}

.detail {
  display: grid;
  grid-template-columns: 8em 1fr;
  gap: 8px 12px;
  margin: 0;
}

.detail dt {
  display: flex;
  align-items: center;
  color: var(--color-sub);
  font-size: 14px;
}

.detail dd {
  margin: 0;
}

.detail dd.soon {
  color: var(--color-danger);
  font-weight: 700;
}

.purpose {
  margin: 0;
  white-space: pre-line;
}

.coverages,
.pdfs {
  margin: 0 0 12px;
  padding: 0;
  list-style: none;
}

.coverages li,
.pdfs li {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 8px;
  min-height: 44px;
  border-bottom: 1px solid var(--color-border);
}

.pdf-buttons {
  display: flex;
  gap: 8px;
}

.icon-button {
  width: 44px;
  padding: 0;
}

.add-pdf {
  display: inline-flex;
  align-items: center;
  border-style: dashed;
}

.field-label {
  display: flex;
  align-items: center;
}

.coverage-row {
  display: flex;
  flex-direction: column;
  gap: 6px;
  padding: 8px 0;
  border-bottom: 1px dashed var(--color-border);
}

.coverage-sub {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 6px;
}

.coverage-sub input {
  min-width: 0;
}

@media (min-width: 768px) {
  .coverage-sub {
    grid-template-columns: 1fr 1fr 1fr 44px;
  }
}

.add-row {
  align-self: flex-start;
  border-style: dashed;
}

.inline {
  display: flex;
  align-items: center;
  gap: 8px;
}

.inline input {
  min-width: 0;
}

.short {
  width: 80px;
}

.check {
  display: flex;
  align-items: center;
  gap: 8px;
  min-height: 44px;
}

.check input {
  width: 20px;
  height: 20px;
  min-height: auto;
}

.right-buttons {
  display: flex;
  gap: 12px;
}
</style>
