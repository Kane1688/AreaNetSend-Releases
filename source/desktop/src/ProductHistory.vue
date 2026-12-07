<script setup lang="ts">
import { computed, inject, nextTick, onMounted, onUnmounted, ref, shallowRef, useId, watch } from 'vue'
import DesktopIcon from './DesktopIcon.vue'
import { translate } from './locale'
import { formatSize, productFeedback, transferStatus, type HistoryItem, type ProductAction, type ProductState, type Transfer } from './product'

const props = defineProps<{ state: ProductState; perform: ProductAction }>()
const emit = defineEmits<{ task: [id: string] }>()
const feedback = inject(productFeedback)
const t = (key: string, fallback: string) => translate(props.state.language, key, fallback)
const actionLabel = () => t('PcUi.historyActions', '更多操作')
const revealLabel = () => props.state.platform === 'macos'
  ? t('PcUi.historyRevealMac', '在访达中显示') : t('PcUi.historyReveal', '在文件夹中显示')
const selectedId = ref('')
const details = ref<HTMLDialogElement>()
const clearPrompt = ref<HTMLDialogElement>()
const deletePrompt = ref<HTMLDialogElement>()
const deleteTarget = ref<HistoryItem>()
const deleting = ref(false)
const history = computed(() => props.state.history ?? [])
interface HistoryBatch {
  key: string
  startedAt: number
  latestFileTime: number
  task?: Transfer
  records: HistoryItem[]
}

const batches = computed(() => {
  const grouped = new Map<string, HistoryBatch>()
  const legacyTasks = new Map<string, HistoryBatch>()
  const hasLegacyRecords = history.value.some(record => !record.transferId)
  for (const task of props.state.transfers ?? []) {
    const key = `${task.direction}:transfer:${task.id}`
    const batch: HistoryBatch = { key, startedAt: task.startedAt ?? 0, latestFileTime: 0, task, records: [] }
    grouped.set(key, batch)
    if (hasLegacyRecords) {
      legacyTasks.set(`${task.direction}:${task.id}`, batch)
      for (const { file } of task.files) legacyTasks.set(`${task.direction}:${task.id}:${file.id}`, batch)
    }
  }
  for (const record of history.value) {
    const key = record.transferId ? `${record.direction}:transfer:${record.transferId}` : `record:${record.id}`
    let batch = record.transferId ? grouped.get(key) : legacyTasks.get(`${record.direction}:${record.id}`)
    if (!batch) {
      batch = { key, startedAt: 0, latestFileTime: 0, records: [] }
      grouped.set(key, batch)
    }
    if (record.startedAt && record.startedAt > 0) batch.startedAt = record.startedAt
    batch.latestFileTime = Math.max(batch.latestFileTime, record.timestamp)
    batch.records.push(record)
  }
  return [...grouped.values()]
    .filter(batch => batch.records.length || batch.task?.status !== 'finished')
    .map(batch => ({ ...batch, timestamp: batch.startedAt || batch.latestFileTime }))
    .sort((first, second) => second.timestamp - first.timestamp)
})
const selected = computed(() => history.value.find(record => record.id === selectedId.value))

const menuId = useId()
const menuElement = ref<HTMLElement>()
const menu = shallowRef<{ id: string; anchor: HTMLButtonElement; left: number; top: number }>()
const menuRecord = computed(() => history.value.find(record => record.id === menu.value?.id))
const isFile = (record: HistoryItem) => Boolean(record.path && !record.text)

function closeMenu(restoreFocus = false) {
  const anchor = menu.value?.anchor
  menu.value = undefined
  if (restoreFocus && anchor?.isConnected) anchor.focus({ preventScroll: true })
}

async function openMenu(event: MouseEvent, record: HistoryItem, atPointer: boolean) {
  const target = event.currentTarget as HTMLElement
  const anchor = atPointer ? target.querySelector<HTMLButtonElement>('.history-actions-button') : target as HTMLButtonElement
  if (!anchor) return
  if (!atPointer && menu.value?.id === record.id) { closeMenu(true); return }
  const box = anchor.getBoundingClientRect()
  const usePointer = atPointer && (event.clientX !== 0 || event.clientY !== 0)
  const x = usePointer ? event.clientX : box.right
  const y = usePointer ? event.clientY : box.bottom + 3
  const current = { id: record.id, anchor, left: x, top: y }
  menu.value = current
  await nextTick()
  const element = menuElement.value
  if (menu.value !== current || !element) return
  const { width, height } = element.getBoundingClientRect()
  const left = usePointer ? x : x - width
  const top = y + height > window.innerHeight - 8 && !usePointer ? box.top - height - 3 : y
  menu.value = { ...current, left: Math.max(8, Math.min(left, window.innerWidth - width - 8)),
    top: Math.max(8, Math.min(top, window.innerHeight - height - 8)) }
  element.querySelector<HTMLElement>('[role="menuitem"]')?.focus({ preventScroll: true })
}

function onMenuKey(event: KeyboardEvent) {
  if (event.key === 'Escape' || event.key === 'Tab') {
    if (event.key === 'Escape') { event.preventDefault(); event.stopPropagation() }
    closeMenu(true)
    return
  }
  if (!['ArrowDown', 'ArrowUp', 'Home', 'End'].includes(event.key)) return
  const items = Array.from(menuElement.value?.querySelectorAll<HTMLElement>('[role="menuitem"]') ?? [])
  const index = items.indexOf(document.activeElement as HTMLElement)
  const next = event.key === 'Home' ? 0 : event.key === 'End' ? items.length - 1
    : (index + (event.key === 'ArrowDown' ? 1 : -1) + items.length) % items.length
  event.preventDefault()
  items[next]?.focus()
}

function closeOutside(event: PointerEvent) {
  const target = event.target as Node
  if (menu.value && !menuElement.value?.contains(target) && !menu.value.anchor.contains(target)) closeMenu()
}

function closeOnViewportChange(event: Event) {
  if (event.type === 'scroll' && event.target === menuElement.value) return
  closeMenu()
}

onMounted(() => {
  document.addEventListener('pointerdown', closeOutside)
  window.addEventListener('resize', closeOnViewportChange)
  window.addEventListener('scroll', closeOnViewportChange, true)
  window.addEventListener('blur', closeOnViewportChange)
})
onUnmounted(() => {
  document.removeEventListener('pointerdown', closeOutside)
  window.removeEventListener('resize', closeOnViewportChange)
  window.removeEventListener('scroll', closeOnViewportChange, true)
  window.removeEventListener('blur', closeOnViewportChange)
})
watch(menuRecord, record => { if (!record) closeMenu() })

function localStamp(timestamp: number) {
  const date = new Date(Math.max(0, timestamp))
  if (!Number.isFinite(date.getTime())) return ''
  const pad = (part: number) => String(part).padStart(2, '0')
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())} ${pad(date.getHours())}:${pad(date.getMinutes())}`
}

function openDetails(record: HistoryItem) {
  closeMenu()
  selectedId.value = record.id
  details.value?.showModal()
}

function useMenuAction(action: string, args: Record<string, unknown>) {
  closeMenu(true)
  void props.perform(action, args)
}

async function removeRecord(id: string) {
  if (await props.perform('removeHistory', { id }) && selectedId.value === id) details.value?.close()
}

async function askToDelete(record: HistoryItem) {
  closeMenu(true)
  deleteTarget.value = record
  await nextTick()
  deletePrompt.value?.showModal()
}

async function deleteFileAndRecord() {
  const record = deleteTarget.value
  if (!record || deleting.value) return
  deleting.value = true
  try {
    if (await props.perform('removeHistory', { id: record.id, deleteFiles: true })) deletePrompt.value?.close()
  } finally { deleting.value = false }
}

async function clearHistory() {
  if (await props.perform('clearHistory')) clearPrompt.value?.close()
}
</script>

<template>
  <section class="history-screen" aria-labelledby="history-title">
    <header class="history-heading">
      <h2 id="history-title">{{ t('History.transferHistory', '传输历史') }}</h2>
    </header>

    <div class="history-toolbar">
      <div v-if="$slots.activity" class="history-activity"><slot name="activity" /></div>
      <button type="button" class="history-icon-button history-folder" :disabled="!state.settings?.destination"
        :aria-label="t('Settings.saveDirectory', '保存目录')" :title="t('Settings.saveDirectory', '保存目录')"
        @click="perform('openSystemPath', { path: state.settings?.destination, directory: true })">
        <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 5h7l2 3h9v12H3z" /></svg>
      </button>
      <button type="button" class="history-icon-button history-trash" :disabled="!history.length"
        :aria-label="t('History.clearHistory', '清空历史')" :title="t('History.clearHistory', '清空历史')"
        @click="clearPrompt?.showModal()">
        <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 6h16M9 6V3h6v3m3 0-1 15H7L6 6m4 4v7m4-7v7" /></svg>
      </button>
    </div>

    <div v-if="!batches.length && !$slots.activity" class="history-empty">
      <DesktopIcon name="history" />
      <p>{{ t('History.noTransfersYet', '暂无传输记录') }}</p>
      <small v-if="!history.length">{{ t('History.completedTransfersWillAppearHere', '完成的传输会显示在这里') }}</small>
    </div>
    <ul v-else-if="batches.length" class="history-batches">
      <li v-for="batch in batches" :key="batch.key" class="history-batch">
        <h3 class="history-batch-heading">
          <time v-if="batch.timestamp">{{ localStamp(batch.timestamp) }}</time>
          <span v-if="batch.task && batch.task.status !== 'finished'">{{ t('PcUi.transferActivity', '传输活动') }}</span>
          <span v-else>{{ batch.records[0]?.direction === 'send' ? t('History.sent', '已发送') : t('History.received', '已接收') }} · {{ batch.records[0]?.peerAlias }}</span>
        </h3>
        <ul class="history-entries">
          <li v-if="batch.task && batch.task.status !== 'finished'" class="history-row">
            <span class="history-file-icon" aria-hidden="true"><DesktopIcon :name="batch.task.direction === 'send' ? 'send' : 'receive'" /></span>
            <button type="button" class="history-row-content" @click="emit('task', batch.task.id)">
              <span class="history-row-name">{{ batch.task.peerAlias }}</span>
              <small>{{ batch.task.direction === 'send' ? t('Common.send', '发送') : t('Common.receive', '接收') }} · {{ transferStatus(batch.task.status, state.language) }}</small>
            </button>
          </li>
          <li v-for="record in batch.records" :key="record.id" class="history-row" @contextmenu.prevent="openMenu($event, record, true)">
            <span class="history-file-icon" aria-hidden="true">
              <svg v-if="record.text" viewBox="0 0 24 24"><path d="M4 5h16M4 10h16M4 15h13M4 20h9" /></svg>
              <svg v-else viewBox="0 0 24 24"><path d="M5 2h9l5 5v15H5zM14 2v6h5m-10 4h6m-6 4h6" /></svg>
            </span>
            <button type="button" class="history-row-content" :aria-label="record.name" @click="openDetails(record)">
              <span class="history-row-name" :title="record.name">{{ record.name }}</span>
              <small>{{ formatSize(record.size) }}</small>
            </button>
            <button type="button" class="history-icon-button history-actions-button" :aria-label="actionLabel()" :title="actionLabel()"
              aria-haspopup="menu" :aria-expanded="menu?.id === record.id" :aria-controls="menu?.id === record.id ? menuId : undefined"
              @click="openMenu($event, record, false)">
              <svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="5" cy="12" r="1" /><circle cx="12" cy="12" r="1" /><circle cx="19" cy="12" r="1" /></svg>
            </button>
          </li>
        </ul>
      </li>
    </ul>

    <div v-if="menu && menuRecord" :id="menuId" ref="menuElement" class="history-menu" role="menu" :aria-label="actionLabel()"
      :style="{ left: menu.left + 'px', top: menu.top + 'px' }" @keydown="onMenuKey" @contextmenu.prevent>
      <template v-if="isFile(menuRecord)">
        <button type="button" role="menuitem" tabindex="-1" @click="useMenuAction('openSystemPath', { path: menuRecord.path })">{{ t('PcUi.historyOpen', '打开') }}</button>
        <button type="button" role="menuitem" tabindex="-1" @click="useMenuAction('copyFileAddress', { path: menuRecord.path })">{{ t('PcUi.historyCopyPath', '复制文件路径') }}</button>
        <button type="button" role="menuitem" tabindex="-1" @click="useMenuAction('openSystemPath', { path: menuRecord.path, directory: true })">{{ revealLabel() }}</button>
      </template>
      <button v-else-if="menuRecord.text" type="button" role="menuitem" tabindex="-1"
        @click="useMenuAction('copy', { text: menuRecord.text })">{{ t('Common.copyText', '复制文本') }}</button>
      <hr v-if="isFile(menuRecord) || menuRecord.text" role="separator" />
      <button type="button" role="menuitem" tabindex="-1"
        @click="useMenuAction('removeHistory', { id: menuRecord.id })">{{ t('PcUi.historyRemoveRecord', '移除记录') }}</button>
      <button v-if="isFile(menuRecord) && menuRecord.direction === 'receive'" type="button" role="menuitem" tabindex="-1"
        class="history-menu-destructive" @click="askToDelete(menuRecord)">{{ t('PcUi.historyDeleteFileAndRecord', '移除记录并删除文件…') }}</button>
    </div>

    <dialog ref="details" class="history-dialog history-detail-dialog" aria-labelledby="history-detail-title"
      @close="selectedId = ''" @keydown.esc.stop>
      <header class="history-dialog-header">
        <h2 id="history-detail-title">{{ t('PcUi.historyDetails', '记录详情') }}</h2>
        <button type="button" class="history-icon-button" :aria-label="t('PcUi.close', '关闭')" autofocus @click="details?.close()">
          <svg viewBox="0 0 24 24" aria-hidden="true"><path d="m6 6 12 12M18 6 6 18" /></svg>
        </button>
      </header>
      <template v-if="selected">
        <h3 class="history-detail-name">{{ selected.name }}</h3>
        <p class="history-detail-meta">{{ selected.peerAlias }} · {{ formatSize(selected.size) }}</p>
        <p class="history-detail-meta">{{ localStamp(selected.timestamp) }}</p>
        <div v-if="selected.text" class="history-detail-body">
          <p class="history-record-text">{{ selected.text }}</p>
          <button type="button" @click="perform('copy', { text: selected.text })">{{ t('Common.copyText', '复制文本') }}</button>
        </div>
        <div v-if="selected.path" class="history-detail-body">
          <p class="history-detail-meta">{{ selected.path }}</p>
          <button v-if="isFile(selected)" type="button" @click="perform('openSystemPath', { path: selected.path })">{{ t('PcUi.historyOpen', '打开') }}</button>
          <button v-if="selected.direction === 'receive' && state.capabilities?.systemShare" type="button" @click="perform('shareReceived', { id: selected.id })">{{ t('History.shareFile', '分享文件') }}</button>
          <button type="button" @click="perform('openSystemPath', { path: selected.path, directory: true })">{{ revealLabel() }}</button>
          <button type="button" @click="perform('copyFileAddress', { path: selected.path })">{{ t('PcUi.historyCopyPath', '复制文件路径') }}</button>
        </div>
        <button type="button" class="history-remove" @click="removeRecord(selected.id)">{{ t('PcUi.historyRemoveRecord', '移除记录') }}</button>
      </template>
      <div v-if="feedback?.message.value" class="dialog-feedback" role="alert">
        <span>{{ feedback.message.value }}</span>
        <button type="button" class="icon-button" :aria-label="t('PcUi.close', '关闭')" @click="feedback.dismiss()"><DesktopIcon name="close" /></button>
      </div>
    </dialog>

    <dialog ref="deletePrompt" class="history-dialog history-delete-dialog" aria-labelledby="history-delete-title"
      @close="deleteTarget = undefined" @cancel.prevent="!deleting && deletePrompt?.close()" @keydown.esc.stop>
      <header class="history-dialog-header">
        <h2 id="history-delete-title">{{ t('PcUi.historyDeleteFileAndRecord', '移除记录并删除文件…').replace(/…$/, '') }}</h2>
      </header>
      <p v-if="deleteTarget">{{ translate(state.language, 'PcUi.historyDeleteFileConfirm', '要删除“{name}”并移除其传输记录吗？', { name: deleteTarget.name }) }}</p>
      <div class="history-confirm-actions">
        <button type="button" autofocus :disabled="deleting" @click="deletePrompt?.close()">{{ t('Library.cancel', '取消') }}</button>
        <button type="button" class="history-delete-confirm" :disabled="deleting" @click="deleteFileAndRecord">
          {{ deleting ? t('Records.deleting', '正在删除…') : t('Records.confirmDelete', '删除') }}
        </button>
      </div>
      <p v-if="feedback?.message.value" class="dialog-feedback" role="alert">{{ feedback.message.value }}</p>
    </dialog>

    <dialog ref="clearPrompt" class="history-dialog" aria-labelledby="history-clear-title" @keydown.esc.stop>
      <header class="history-dialog-header">
        <h2 id="history-clear-title">{{ t('History.clearHistory', '清空历史') }}</h2>
      </header>
      <p>{{ t('PcUi.clearHistoryConfirm', '清空传输记录？文件会保留在原来的位置。') }}</p>
      <div class="history-confirm-actions">
        <button type="button" autofocus @click="clearPrompt?.close()">{{ t('Library.cancel', '取消') }}</button>
        <button type="button" class="primary" @click="clearHistory">{{ t('PcUi.confirm', '确定') }}</button>
      </div>
      <div v-if="feedback?.message.value" class="dialog-feedback" role="alert">
        <span>{{ feedback.message.value }}</span>
        <button type="button" class="icon-button" :aria-label="t('PcUi.close', '关闭')" @click="feedback.dismiss()"><DesktopIcon name="close" /></button>
      </div>
    </dialog>
  </section>
</template>

<style scoped>
.history-screen { padding: 24px 15px 30px; color: var(--foreground, #20252b); }
.history-heading h2, .history-dialog-header h2 { margin: 0; font-size: 22px; line-height: 1.45; }
.history-toolbar { display: flex; justify-content: end; align-items: center; gap: 2px; margin: 14px 0 12px; }
.history-activity { margin-inline-end: auto; }
button.history-icon-button {
  display: grid;
  flex: 0 0 auto;
  place-items: center;
  inline-size: 40px;
  block-size: 40px;
  padding: 0;
  border: 0;
  border-radius: 8px;
  color: var(--muted, #65707c);
  background: transparent;
}
button.history-icon-button:hover, button.history-row-content:hover { background: var(--highlight, #e7ebef); }
button.history-folder { color: #a26e32; }
button.history-trash { color: var(--danger, #aa4040); }
.history-icon-button svg, .history-file-icon svg, .history-empty svg {
  inline-size: 22px;
  block-size: 22px;
  fill: none;
  stroke: currentColor;
  stroke-width: 1.75;
  stroke-linecap: round;
  stroke-linejoin: round;
}
.history-empty { display: grid; justify-items: center; gap: 6px; padding: 22px 15px 30px; text-align: center; }
.history-empty svg { inline-size: 64px; block-size: 64px; margin-block-end: 12px; color: var(--muted, #65707c); }
.history-empty p { font-size: 18px; }
.history-empty small { font-size: 14px; }
.history-batches, .history-entries { margin: 0; padding: 0; list-style: none; }
.history-batch + .history-batch { margin-block-start: 16px; }
.history-batch-heading {
  display: flex; flex-wrap: wrap; align-items: baseline; gap: 4px 12px;
  margin: 0; padding-block: 5px; border-block-end: 1px solid var(--line, #dbe0e6);
  font-size: 13px; font-weight: 600; line-height: 1.45;
}
.history-batch-heading time { white-space: nowrap; font-variant-numeric: tabular-nums; }
.history-batch-heading span { color: var(--muted, #65707c); font-weight: 400; overflow-wrap: anywhere; }
.history-row { display: flex; align-items: center; gap: 10px; padding-block: 10px; }
.history-file-icon { display: grid; flex: 0 0 40px; place-items: center; color: var(--accent, #007bff); }
.history-file-icon svg { inline-size: 31px; block-size: 31px; }
button.history-row-content {
  display: grid;
  flex: 1 1 auto;
  min-inline-size: 0;
  padding: 5px;
  border: 0;
  border-radius: 6px;
  background: transparent;
  text-align: start;
}
.history-row-name { overflow: hidden; font-size: 16px; font-weight: 400; line-height: 23px; text-overflow: ellipsis; }
.history-row small { margin: 0; font-size: 12px; font-weight: 400; line-height: 17px; }
.history-menu {
  position: fixed; z-index: 20; box-sizing: border-box; inline-size: max-content; min-inline-size: min(170px, calc(100vw - 16px));
  max-inline-size: calc(100vw - 16px); max-block-size: calc(100dvh - 16px); overflow: auto;
  padding: 5px; border: 1px solid var(--line, #dbe0e6); border-radius: 10px; background: var(--surface, #fff);
  box-shadow: 0 8px 24px rgb(0 0 0 / 18%);
}
.history-menu button {
  display: block; inline-size: 100%; min-block-size: 30px; padding: 5px 10px; border: 0; border-radius: 5px;
  background: transparent; color: var(--foreground, #20252b); font-size: 13px; line-height: 1.4; text-align: start;
}
.history-menu button:hover, .history-menu button:focus-visible { background: var(--highlight, #e7ebef); outline: none; }
.history-menu hr { margin: 4px 5px; border: 0; border-block-start: 1px solid var(--line, #dbe0e6); }
.history-menu .history-menu-destructive, .history-delete-confirm { color: var(--danger, #aa4040); }
.history-dialog {
  box-sizing: border-box;
  inline-size: min(560px, calc(100vw - 60px));
  min-block-size: min(240px, calc(100dvh - 60px));
  max-block-size: calc(100dvh - 60px);
  padding: 24px;
  overflow: auto;
  border: 0;
  border-radius: 24px;
  color: var(--foreground, #20252b);
  background: var(--surface-soft, #f4f5f7);
}
.history-detail-dialog { min-block-size: min(580px, calc(100dvh - 60px)); }
.history-delete-dialog { inline-size: min(400px, calc(100vw - 40px)); min-block-size: 0; }
.history-delete-dialog p { overflow-wrap: anywhere; }
.history-dialog::backdrop { background: rgb(0 0 0 / 45%); }
.history-dialog-header { display: flex; align-items: center; justify-content: space-between; gap: 8px; margin-block-end: 16px; }
.history-detail-name { margin: 0 0 3px; font-size: 18px; font-weight: 600; overflow-wrap: anywhere; }
.history-detail-meta { color: var(--muted, #65707c); font-size: 13px; line-height: 1.45; overflow-wrap: anywhere; }
.history-detail-body { display: grid; gap: 2px; margin-block-start: 16px; }
.history-record-text { max-block-size: 230px; overflow: auto; white-space: pre-wrap; overflow-wrap: anywhere; }
.history-detail-body button, button.history-remove { min-block-size: 40px; border: 0; background: var(--highlight, #eef0f2); white-space: normal; }
.history-detail-body button:hover, button.history-remove:hover { background: var(--line, #e2e6ea); }
button.history-remove { inline-size: 100%; margin-block-start: 15px; }
.history-confirm-actions { display: flex; justify-content: end; gap: 8px; margin-block-start: 18px; }
</style>
