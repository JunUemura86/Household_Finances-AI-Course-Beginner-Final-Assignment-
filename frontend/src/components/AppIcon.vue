<script setup lang="ts">
// 線で描いた小さなアイコン（D-3 4）。ライブラリは使わず、自分で描いた SVG を名前で呼び出す
// 色は周りの文字の色（currentColor）、大きさは size（px）で決める
import { computed } from 'vue'

type Shape =
  | { tag: 'path'; d: string }
  | { tag: 'rect'; x: number; y: number; width: number; height: number; rx: number }
  | { tag: 'circle'; cx: number; cy: number; r: number }

const path = (d: string): Shape => ({ tag: 'path', d })
const rect = (x: number, y: number, width: number, height: number, rx: number): Shape => ({
  tag: 'rect',
  x,
  y,
  width,
  height,
  rx,
})
const circle = (cx: number, cy: number, r: number): Shape => ({ tag: 'circle', cx, cy, r })

const icons = {
  home: [
    rect(3, 3, 7, 7, 1.5),
    rect(14, 3, 7, 7, 1.5),
    rect(3, 14, 7, 7, 1.5),
    rect(14, 14, 7, 7, 1.5),
  ],
  book: [
    path('M5 5a2 2 0 0 1 2-2h12v15H7a2 2 0 0 0-2 2z'),
    path('M5 20a2 2 0 0 0 2 1h12v-3'),
    path('M9 7h6M9 11h4'),
  ],
  bank: [path('M3 10l9-6 9 6M5 10v8M9.5 10v8M14.5 10v8M19 10v8M3 20h18')],
  shield: [path('M12 3l8 3v6c0 4.5-3.4 8-8 9-4.6-1-8-4.5-8-9V6z'), path('M9 12l2 2 4-4')],
  house: [path('M3 11l9-7 9 7'), path('M5 10v10h14V10'), path('M10 20v-6h4v6')],
  settings: [
    path('M4 6h9M17 6h3M4 12h3M11 12h9M4 18h11M19 18h1'),
    circle(15, 6, 2),
    circle(9, 12, 2),
    circle(17, 18, 2),
  ],
  logout: [path('M14 4h4a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2h-4'), path('M9 16l-4-4 4-4M5 12h11')],
  menu: [path('M4 7h16M4 12h16M4 17h16')],
  close: [path('M6 6l12 12M18 6L6 18')],
  wallet: [rect(3, 6, 18, 13, 2), path('M3 10h18M16 14.5h2')],
  creditCard: [rect(2.5, 5, 19, 14, 2.5), path('M2.5 9.5h19M6 15h4')],
  pie: [path('M12 3a9 9 0 1 0 9 9h-9z'), path('M15 3.5A9 9 0 0 1 20.5 9H15z')],
  calendar: [rect(3, 5, 18, 16, 2), path('M3 10h18M8 3v4M16 3v4')],
  chevronLeft: [path('M15 6l-6 6 6 6')],
  chevronRight: [path('M9 6l6 6-6 6')],
  chevronUp: [path('M6 15l6-6 6 6')],
  chevronDown: [path('M6 9l6 6 6-6')],
  tag: [path('M3 12V4h8l10 10-8 8z'), circle(7.5, 8.5, 1.5)],
  check: [path('M5 12l5 5 9-10')],
  alert: [path('M12 4l9 16H3z'), path('M12 10v4M12 17.5v.01')],
  search: [circle(11, 11, 6.5), path('M16 16l4.5 4.5')],
  upload: [
    path('M12 15V4M7.5 8.5L12 4l4.5 4.5'),
    path('M4 15v3a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-3'),
  ],
  chart: [path('M4 20h16'), path('M7 16v-5M12 16V6M17 16v-8')],
  trophy: [
    path('M8 4h8v5a4 4 0 0 1-8 0z'),
    path('M8 6H5a3 3 0 0 0 3 4M16 6h3a3 3 0 0 1-3 4M12 13v4M8.5 20h7M10 17h4'),
  ],
  plus: [path('M12 5v14M5 12h14')],
  edit: [path('M4 20h4L19 9l-4-4L4 16z'), path('M13.5 6.5l4 4')],
  file: [path('M6 3h8l4 4v14H6z'), path('M14 3v4h4M9 12h6M9 16h6')],
  question: [
    circle(12, 12, 9),
    path('M9.5 9.5a2.5 2.5 0 1 1 3.5 2.3c-.6.3-1 .8-1 1.5v.4M12 17v.01'),
  ],
} satisfies Record<string, Shape[]>

export type IconName = keyof typeof icons

const props = withDefaults(defineProps<{ name: IconName; size?: number }>(), { size: 20 })

const shapes = computed<Shape[]>(() => icons[props.name])
</script>

<template>
  <!-- tag は形の名前なので、属性としては渡さない（undefined にすると付かない） -->
  <svg
    class="app-icon"
    viewBox="0 0 24 24"
    :width="size"
    :height="size"
    aria-hidden="true"
    focusable="false"
  >
    <component
      :is="shape.tag"
      v-for="(shape, i) in shapes"
      :key="i"
      v-bind="{ ...shape, tag: undefined }"
    />
  </svg>
</template>

<style scoped>
.app-icon {
  flex: none;
  fill: none;
  stroke: currentColor;
  stroke-width: 1.8;
  stroke-linecap: round;
  stroke-linejoin: round;
}
</style>
