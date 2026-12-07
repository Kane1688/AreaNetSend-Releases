<script setup lang="ts">
import { computed, nextTick, ref, watch } from 'vue'
import DesktopDialog from './DesktopDialog.vue'
import { translate } from './locale'
import { formatSize, transferStatus } from './product'
import { transferProgressStatus, type TransferProgressRow } from './send-progress'
import { formatTransferRate, type TransferRates } from './transfer-rate'

const props = withDefaults(defineProps<{ rows: TransferProgressRow[]; language?: string; rates: TransferRates; direction?: 'send' | 'receive' }>(), { direction: 'send' })
const emit = defineEmits<{ close: []; cancel: [id: string] }>()
const confirm = ref<HTMLButtonElement>()
const title = computed(() => translate(props.language, props.direction === 'receive' ? 'Transfer.receiveProgress' : 'Transfer.sendProgress'))
const active = computed(() => props.rows.some(row => row.active))
const status = computed(() => transferProgressStatus(props.rows))
const totals = computed(() => props.rows.reduce((result, row) => ({
  bytes: result.bytes + row.bytes,
  total: result.total + row.total,
  rate: result.rate + (row.id ? props.rates.get(row.id) ?? 0 : 0),
}), { bytes: 0, total: 0, rate: 0 }))
const aggregateVisible = computed(() => props.rows.length > 1 && props.rows.some(hasProgress))
const startError = computed(() => props.rows.every(row => !row.id) ? props.rows.find(row => row.error)?.error : undefined)

watch(active, async (sending) => {
  if (sending) return
  await nextTick()
  confirm.value?.focus()
})

function statusText(value: string) {
  if (value === 'waiting' || value === 'hashing') return translate(props.language, 'Transfer.waitingForReceiver')
  if (value === 'partial') return translate(props.language, props.direction === 'receive' ? 'Transfer.partiallyReceived' : 'Transfer.partiallySent')
  return transferStatus(value, props.language)
}

function hasProgress(row: TransferProgressRow) {
  return isTransferring(row.status) || row.bytes > 0 || row.delivered
}

function isTransferring(status: string) {
  return status === 'sending' || status === 'receiving'
}

function percent(bytes: number, total: number, finished: boolean) {
  return finished ? 100 : total > 0 ? Math.min(100, Math.floor(bytes * 100 / total)) : 0
}
</script>

<template>
  <DesktopDialog :title="title" :close-label="translate(language, 'PcUi.close')" :hide-feedback="!!startError" persistent>
    <p class="progress-status" role="status" :class="{ danger: !active && status !== 'finished' }">{{ statusText(status) }}</p>
    <p v-if="startError" class="danger progress-error" role="alert">{{ startError }}</p>
    <div v-if="aggregateVisible" class="progress-summary">
      <progress :value="percent(totals.bytes, totals.total, status === 'finished')" max="100" :aria-label="title" />
      <div class="progress-meta">
        <span>{{ formatSize(totals.bytes) }} / {{ formatSize(totals.total) }} · {{ percent(totals.bytes, totals.total, status === 'finished') }}%</span>
        <span v-if="isTransferring(status)">{{ formatTransferRate(totals.rate, language) }}</span>
      </div>
    </div>
    <ul class="progress-devices">
      <li v-for="row in rows" :key="row.id || row.peerId">
        <div class="progress-device">
          <div class="progress-device-label">
            <strong class="ellipsize" :title="row.alias">{{ row.alias }}</strong>
            <small v-if="rows.length > 1">{{ statusText(row.status) }}</small>
          </div>
          <button v-if="row.active && row.id" type="button" class="soft-button" @click="emit('cancel', row.id)">{{ translate(language, 'Transfer.cancelTransfer') }}</button>
        </div>
        <template v-if="hasProgress(row)">
          <progress :value="percent(row.bytes, row.total, row.status === 'finished')" max="100" :aria-label="row.alias" />
          <div class="progress-meta">
            <span>{{ formatSize(row.bytes) }} / {{ formatSize(row.total) }} · {{ percent(row.bytes, row.total, row.status === 'finished') }}%</span>
            <span v-if="isTransferring(row.status) && row.id">{{ formatTransferRate(rates.get(row.id) ?? 0, language) }}</span>
          </div>
        </template>
        <p v-if="row.clipboardReady && !row.active" class="progress-meta">{{ translate(language, direction === 'send' ? 'Send.clipboardDelivered' : 'Send.clipboardReady') }}</p>
        <p v-if="row.error && !startError" class="danger progress-error">{{ row.error }}</p>
      </li>
    </ul>
    <div v-if="!active" class="actions footer-actions">
      <button ref="confirm" type="button" class="primary" data-autofocus @click="emit('close')">{{ translate(language, 'Transfer.confirm') }}</button>
    </div>
  </DesktopDialog>
</template>

<style scoped>
.progress-status { font-size: 15px; font-weight: 650; }
.progress-summary { margin-top: 12px; }
.progress-devices { display: grid; gap: 8px; padding: 0; margin: 14px 0 0; list-style: none; }
.progress-devices li { min-width: 0; padding: 12px; border-radius: 12px; background: var(--surface); }
.progress-device, .progress-meta { display: flex; justify-content: space-between; align-items: center; gap: 8px; }
.progress-device-label { display: grid; min-width: 0; gap: 2px; }
.progress-device-label small, .progress-meta { color: var(--muted); font-size: 12px; }
.progress-meta { flex-wrap: wrap; margin-top: 5px; font-variant-numeric: tabular-nums; }
.progress-error { margin-top: 6px; overflow-wrap: anywhere; font-size: 12px; }
progress { display: block; width: 100%; height: 7px; margin-top: 8px; border: 0; border-radius: 4px; overflow: hidden; background: var(--line); }
progress::-webkit-progress-bar { background: var(--line); }
progress::-webkit-progress-value { border-radius: 4px; background: var(--accent); }
</style>
