<script setup lang="ts">
import { computed } from 'vue'
import type { Peer } from './product'

const props = defineProps<{ peer: Peer }>()
const kind = computed(() => props.peer.deviceKind || (props.peer.deviceType === 'tablet' ? 'tablet' : props.peer.deviceType === 'mobile' ? 'phone' : 'computer'))
const tint = computed(() => {
  if (['iphone', 'mac', 'windows'].includes(kind.value)) return 'blue'
  if (['ipad', 'harmony'].includes(kind.value)) return 'purple'
  if (kind.value === 'android') return 'android-device'
  if (kind.value === 'linux') return 'orange'
  return 'teal'
})
const androidBrands = [
  { prefix: /^(?:(?:xiaomi|小米)\s+)?(?:redmi\b|红米)/i, name: 'Redmi', mark: 'R' },
  { prefix: /^(?:(?:xiaomi|小米)\s+)?poco\b/i, name: 'POCO', mark: 'P' },
  { prefix: /^(?:xiaomi\b|小米)/i, name: 'Xiaomi', mark: 'mi' },
  { prefix: /^(?:samsung\b|galaxy\b|三星)/i, name: 'Samsung', mark: 'S' },
  { prefix: /^(?:oppo\b|欧珀)/i, name: 'OPPO', mark: 'O' },
  { prefix: /^(?:oneplus\b|一加)/i, name: 'OnePlus', mark: '1+' },
  { prefix: /^(?:realme\b|真我)/i, name: 'realme', mark: 'r' },
  { prefix: /^(?:vivo\s+)?iqoo\b/i, name: 'iQOO', mark: 'iQ' },
  { prefix: /^vivo\b/i, name: 'vivo', mark: 'v' },
  { prefix: /^(?:honor\b|荣耀)/i, name: 'HONOR', mark: 'H' },
  { prefix: /^(?:huawei\b|华为)/i, name: 'Huawei', mark: 'HW' },
  { prefix: /^(?:google\b|pixel\b)/i, name: 'Google', mark: 'G' },
  { prefix: /^(?:motorola\b|moto\b|摩托罗拉)/i, name: 'Motorola', mark: 'M' },
]
const androidBrand = computed(() => {
  if (kind.value !== 'android') return undefined
  const model = props.peer.model?.trim() ?? ''
  return androidBrands.find(({ prefix }) => prefix.test(model))
})
const phone = 'M11 2.5H21C23 2.5 24 3.7 24 5.5V26.5C24 28.3 23 29.5 21 29.5H11C9 29.5 8 28.3 8 26.5V5.5C8 3.7 9 2.5 11 2.5Z'
const monitor = 'M5 5H27C28.1 5 29 5.9 29 7V21C29 22.1 28.1 23 27 23H5C3.9 23 3 22.1 3 21V7C3 5.9 3.9 5 5 5ZM16 23V28M10 28H22'
const tablet = 'M7 3H25C26.7 3 27.5 4 27.5 5.5V26.5C27.5 28 26.7 29 25 29H7C5.3 29 4.5 28 4.5 26.5V5.5C4.5 4 5.3 3 7 3Z'
</script>

<template>
  <span class="icon-tile peer-device-icon" :class="tint" :data-device-kind="kind" :title="androidBrand?.name">
    <svg viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
      <template v-if="kind === 'iphone'"><path :d="phone"/><path d="M14 4.5H18C19.6 4.5 19.6 7 18 7H14C12.4 7 12.4 4.5 14 4.5Z" fill="currentColor"/><path d="M13 26.5H19"/></template>
      <template v-else-if="kind === 'ipad' || kind === 'tablet'"><path :d="tablet"/><template v-if="kind === 'ipad'"><path d="M14 26.5H18"/><circle cx="16" cy="5.5" r=".65" fill="currentColor"/></template><circle v-else cx="16" cy="26.5" r=".8"/></template>
      <template v-else-if="kind === 'mac'"><path d="M6 5H26C27.1 5 28 5.9 28 7V23H4V7C4 5.9 4.9 5 6 5ZM4 23L1.5 26C1.5 27 2.6 27.5 4 27.5H28C29.4 27.5 30.5 27 30.5 26L28 23M12 23L13 24.5H19L20 23"/><path d="M16 8L14.3 15H17V19M10.5 15.8C13 19.5 19 19.5 21.5 15.8" stroke-width="1.2"/><circle cx="11" cy="11" r=".65" fill="currentColor"/><circle cx="21" cy="11" r=".65" fill="currentColor"/></template>
      <template v-else-if="kind === 'windows'"><path :d="monitor"/><path d="M10 9H15V14H10ZM17 9H22V14H17ZM10 16H15V21H10ZM17 16H22V21H17Z" fill="currentColor" stroke="none"/></template>
      <template v-else-if="kind === 'android'">
        <path v-if="peer.deviceType === 'tablet'" :d="tablet"/>
        <path v-else :d="phone"/>
        <circle cx="16" cy="6" r=".85" fill="currentColor" stroke="none"/>
        <path d="M13.5 26H18.5" stroke-width="1.3"/>
        <text v-if="androidBrand" class="android-brand-mark" x="16" y="16" dominant-baseline="central" text-anchor="middle" fill="currentColor" stroke="none">{{ androidBrand.mark }}</text>
      </template>
      <template v-else-if="kind === 'harmony'"><template v-if="peer.deviceType === 'mobile' || peer.deviceType === 'tablet'"><path :d="phone"/><circle cx="16" cy="15" r="4.6"/><path d="M12 22H20M14 5.5H18M13 26.5H19"/></template><template v-else><path :d="monitor"/><circle cx="16" cy="13" r="4.6"/><path d="M12 20H20"/></template></template>
      <template v-else-if="kind === 'linux'"><path :d="monitor"/><path d="M11.5 17C10 13 11.5 8 16 8C20.5 8 22 13 20.5 17L22 20H10Z" fill="currentColor" stroke="none"/><path d="M12.3 17C12 13 13 12 16 12C19 12 20 13 19.7 17C19.7 19 12.3 19 12.3 17Z" fill="var(--surface)" stroke="none"/><circle cx="14.2" cy="10.6" r=".7" fill="var(--surface)" stroke="none"/><circle cx="17.8" cy="10.6" r=".7" fill="var(--surface)" stroke="none"/><path d="M14.4 12.5H17.6L16 14Z" fill="currentColor" stroke="none"/></template>
      <template v-else-if="kind === 'phone'"><path :d="phone"/><path d="M13 5.5H19"/><circle cx="16" cy="26.5" r=".8"/></template>
      <path v-else :d="monitor"/>
    </svg>
  </span>
</template>

<style scoped>
.peer-device-icon { width: 54px; height: 54px; border-radius: 27%; }
.peer-device-icon svg { width: 72%; height: 72%; }
.android-device { --icon-tint: transparent; --icon-color: var(--gray); }
.android-brand-mark { font-family: Inter, 'Segoe UI', sans-serif; font-size: 7.5px; font-weight: 650; }
</style>
