<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import DesktopIcon from './DesktopIcon.vue'
import { translate } from './locale'
import { callProduct, type ProductAction, type ProductState } from './product'

const props = defineProps<{ state: ProductState; perform: ProductAction; available: boolean }>()
const canvas = ref<HTMLCanvasElement>()
const visible = ref(false)
const updateVisibility = () => { visible.value = !document.hidden }
const t = (key: string) => translate(props.state.language, key)
const addresses = computed(() => props.available ? props.state.browserReceive?.addresses ?? [] : [])
const rows = computed(() => addresses.value.length ? props.state.browserReceive?.qrRows ?? [] : [])
const validRows = computed(() => rows.value.length > 0 && rows.value.every(row => row.length === rows.value.length && /^[01]+$/.test(row)))

function draw() {
  const target = canvas.value
  if (!target || !validRows.value) return
  const size = rows.value.length
  const cell = 5
  target.width = target.height = (size + 8) * cell
  const context = target.getContext('2d')
  if (!context) return
  context.fillStyle = '#ffffff'
  context.fillRect(0, 0, target.width, target.height)
  context.fillStyle = '#111111'
  rows.value.forEach((row, y) => {
    Array.from(row).forEach((bit, x) => {
      if (bit === '1') context.fillRect((x + 4) * cell, (y + 4) * cell, cell, cell)
    })
  })
}

watch([rows, canvas], draw, { flush: 'post' })
function setQrVisible(show: boolean) {
  void callProduct('setBrowserQrVisible', { visible: show }).catch(() => {})
}
const watching = computed(() => visible.value && props.available)
watch(watching, setQrVisible, { flush: 'sync' })
onMounted(() => {
  draw()
  updateVisibility()
  document.addEventListener('visibilitychange', updateVisibility)
})
onUnmounted(() => {
  document.removeEventListener('visibilitychange', updateVisibility)
  if (watching.value) setQrVisible(false)
})
</script>

<template>
  <section class="receive-qr-panel" aria-labelledby="receive-qr-title">
    <h2 id="receive-qr-title">{{ t('Receive.receiveByQr') }}</h2>
    <p class="receive-qr-hint">{{ t('Receive.scanAddressHint') }}</p>
    <div v-if="validRows" class="receive-qr-code">
      <canvas ref="canvas" role="img" :aria-label="`${t('Receive.scanWebPage')} ${addresses[0]}`" />
    </div>
    <div v-else class="receive-qr-empty" role="status">
      <DesktopIcon name="qr" />
      <p>{{ t(addresses.length ? 'Receive.qrUnavailable' : 'Receive.noAvailableAddress') }}</p>
    </div>
    <div v-if="addresses.length" class="receive-browser-addresses">
      <div v-for="address in addresses" :key="address" class="receive-browser-address">
        <div><span>{{ t('Receive.connectionAddress') }}</span><p :title="address">{{ address }}</p></div>
        <button type="button" class="icon-button" :aria-label="t('Receive.copyAddress')" :title="t('Receive.copyAddress')" @click="perform('copy', { text: address })"><DesktopIcon name="copy" /></button>
      </div>
    </div>
  </section>
</template>

<style scoped>
.receive-qr-panel { min-inline-size: 0; padding: 28px; border-radius: 24px; background: var(--surface); text-align: center; }
h2 { margin: 0; font-size: 21px; font-weight: 650; line-height: 1.4; }
.receive-qr-hint { margin: 10px 0 22px; color: var(--muted); font-size: 13px; line-height: 1.7; }
.receive-qr-code { margin-inline: auto; inline-size: min(100%, 228px); aspect-ratio: 1; border: 1px solid var(--line); border-radius: 15px; overflow: hidden; background: #fff; }
canvas { display: block; inline-size: 100%; block-size: 100%; image-rendering: pixelated; }
.receive-qr-empty { display: grid; align-content: center; justify-items: center; gap: 14px; min-block-size: 228px; color: var(--muted); }
.receive-qr-empty svg { inline-size: 48px; block-size: 48px; opacity: .6; }
.receive-qr-empty p { max-inline-size: 240px; margin: 0; font-size: 13px; line-height: 1.7; }
.receive-browser-addresses { display: grid; gap: 8px; margin-block-start: 22px; text-align: start; }
.receive-browser-address { display: flex; align-items: center; gap: 6px; min-inline-size: 0; padding: 10px 8px 10px 12px; border-radius: 12px; background: var(--tint); }
.receive-browser-address > div { flex: 1; min-inline-size: 0; }
.receive-browser-address span { color: var(--muted); font-size: 11px; }
.receive-browser-address p { margin: 3px 0 0; color: var(--foreground); font-size: 12px; line-height: 1.6; white-space: normal; overflow-wrap: anywhere; user-select: text; }
.receive-browser-address .icon-button { inline-size: 36px; block-size: 36px; color: var(--accent); }
.receive-browser-address .icon-button svg { inline-size: 22px; block-size: 22px; }
</style>
