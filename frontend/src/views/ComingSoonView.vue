<script setup lang="ts">
// まだ作っていない画面の仮の表示（モックを作り終えたら消す）
import { useRoute } from 'vue-router'

const route = useRoute()
</script>

<template>
  <div class="card coming-soon">
    <p>「{{ route.meta.title }}」の画面は、モックの {{ route.meta.round }} 回目で作ります。</p>
    <RouterLink v-if="route.meta.layout === 'none'" to="/">ホームへ戻る</RouterLink>
  </div>
</template>

<style scoped>
.coming-soon {
  margin: 16px;
  color: var(--color-sub);
}
</style>
