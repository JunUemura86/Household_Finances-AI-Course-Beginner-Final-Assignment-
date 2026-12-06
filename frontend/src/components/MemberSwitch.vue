<script lang="ts">
// 名義の一覧は変わらないので、一度読み込んだら、どの画面でも使い回す
import { ref } from 'vue'
import { fetchMembers } from '@/api/settings'
import type { Member } from '@/types/models'

const members = ref<Member[]>([])
let loading: Promise<void> | null = null

function loadMembers(): Promise<void> {
  loading ??= fetchMembers()
    .then((list) => {
      members.value = list
    })
    .catch(() => {
      // 読み込めなくても「夫婦合計」だけで使える。次に画面を開いたときに読み直す
      loading = null
    })
  return loading
}
</script>

<script setup lang="ts">
// 名義の切り替え（夫婦合計／夫／妻）。SC-01・SC-02・SC-05・SC-08 だけに出す（D-3 2）
// 名義は API-21 から読み込む。並んだボタン（Naive UI の NRadioGroup）で、1回押すだけで切り替える（D-3 4）
import { computed, onMounted } from 'vue'
import { NRadioButton, NRadioGroup } from 'naive-ui'
import { filters } from './useFilters'

onMounted(() => void loadMembers())

const value = computed({
  get: () => (filters.memberId === null ? '' : String(filters.memberId)),
  set: (v: string) => {
    filters.memberId = v === '' ? null : Number(v)
  },
})
</script>

<template>
  <NRadioGroup v-model:value="value" size="large" class="member-switch" aria-label="名義">
    <NRadioButton value="">夫婦合計</NRadioButton>
    <NRadioButton v-for="m in members" :key="m.id" :value="String(m.id)">{{ m.name }}</NRadioButton>
  </NRadioGroup>
</template>

<style scoped>
.member-switch {
  background: #fff;
  border-radius: 8px;
}
</style>
