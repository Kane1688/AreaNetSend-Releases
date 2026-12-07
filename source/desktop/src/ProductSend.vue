<script setup lang="ts">
import { getCurrentWindow } from '@tauri-apps/api/window'
import { computed, nextTick, onMounted, onUnmounted, ref, watch } from 'vue'
import DesktopDialog from './DesktopDialog.vue'
import DesktopIcon from './DesktopIcon.vue'
import PeerDeviceIcon from './PeerDeviceIcon.vue'
import { callProduct, formatSize, ProductActionError, productStatus, sourceFolderName, transferPercent, transferStatus, type Peer, type ProductAction, type ProductState, type SharedFile } from './product'
import { orderedPeers, peerTransfer, RecipientSelection } from './recipient-selection'
import { translate } from './locale'
import type { SendProgressTarget } from './send-progress'
import { formatTransferRate, hasTransferRate, type TransferRates } from './transfer-rate'

const props = defineProps<{ state: ProductState; perform: ProductAction; active: boolean; sendBusy?: boolean; rates?: TransferRates }>()
const emit = defineEmits<{ send: [targets: SendProgressTarget[]]; 'send-browser': [target: SendProgressTarget]; task: [id: string]; troubleshoot: []; error: [message: string] }>()
const dialog = ref<'text' | 'address' | 'recipients'>()
const text = ref('')
const editing = ref<SharedFile>()
const selectionList = ref<HTMLElement>()
const selectedEntry = ref<string>()
const renameDraft = ref<{ key: string; fileId: string; name: string; saving: boolean }>()
const host = ref('')
const port = ref<number | ''>('')
const recipients = ref(new RecipientSelection())
const busy = ref(false)
const dropTarget = ref<HTMLElement>()
const dropInside = ref(false)
const importRequest = ref<string>()
let mounted = false
let unlisten: (() => void) | undefined
let dialogGeneration = 0
let nameClickTimer: number | undefined

const files = computed(() => props.state.selection ?? [])
const hasClipboard = computed(() => files.value.some(file => !!file.clipboardKind))
const noTargetsMessage = computed(() => t(hasClipboard.value ? 'Send.clipboardPeerRequired' : 'Send.noOnlineDevices'))
const eligible = (peer: Peer) => peer.online && (!hasClipboard.value || peer.clipboardTransfer)
type SelectionFolder = { key: string; name: string; size: number; path: string; ids: string[]; file?: never }
type SelectionEntry = SelectionFolder | { key: string; name: string; size: number; file: SharedFile }
const selectionEntries = computed(() => {
  const entries: SelectionEntry[] = []
  const folders = new Map<string, SelectionFolder>()
  for (const file of files.value) {
    const path = file.sourceFolder
    if (!path) {
      entries.push({ key: `file:${file.id}`, name: file.name, size: file.size, file })
      continue
    }
    let folder = folders.get(path)
    if (!folder) {
      folder = { key: `folder:${path}`, name: sourceFolderName(path), size: 0, path, ids: [] }
      folders.set(path, folder)
      entries.push(folder)
    }
    folder.ids.push(file.id)
    folder.size += file.size
  }
  return entries
})
const selectionSize = computed(() => files.value.reduce((sum, file) => sum + file.size, 0))
const peers = computed(() => props.state.peers ?? [])
const visiblePeers = computed(() => orderedPeers(peers.value))
const onlineTargets = computed(() => [
  ...visiblePeers.value.filter(eligible).map(peer => ({ id: peer.id, alias: peer.alias, ip: peer.ip, peer })),
  ...(hasClipboard.value ? [] : props.state.browserPeers ?? []).map(peer => ({ id: peer.id, alias: `${t('CoreMessages.browserRecipient')} · ${peer.code}`, ip: peer.ip, peer: undefined })),
])
const selected = computed(() => recipients.value.ids.filter(id => onlineTargets.value.some(peer => peer.id === id) && !taskForId(id)))
const implicitRecipient = computed(() => {
  if (!recipients.value.allowsImplicitRecipient || onlineTargets.value.length !== 1) return
  const target = onlineTargets.value[0]
  if (!taskForId(target.id)) return target
})
const sendRecipients = computed(() => implicitRecipient.value ? [implicitRecipient.value.id] : selected.value)
const discovering = computed(() => props.state.discovering ?? props.state.discoveryBusy ?? false)
const t = (key: string, fallback = '', values?: Record<string, string | number>) => translate(props.state.language, key, fallback, values)
const peerName = (peer: Peer) => peer.alias
function taskForId(id: string) {
  return peerTransfer(props.state.transfers ?? [], id)
}
const taskFor = (peer: Peer) => taskForId(peer.id)
const picker = [
  { name: 'file', label: 'PcSend.files', tint: 'blue' },
  { name: 'folder', label: 'PcSend.folder', tint: 'orange' },
  { name: 'text', label: 'PcSend.text', tint: 'purple' },
  { name: 'clipboard', label: 'Send.clipboard', tint: 'green' },
] as const

watch([() => props.active, () => props.sendBusy, dialog, () => props.state.incoming?.id], () => {
  invalidateImport()
  closeRename()
}, { flush: 'sync' })
watch(() => props.active, active => { if (!active) { dialogGeneration++; dialog.value = undefined } })
watch(() => props.state, state => recipients.value.observe(state), { immediate: true })
watch(selectionEntries, entries => {
  if (selectedEntry.value && !entries.some(entry => entry.key === selectedEntry.value)) {
    selectedEntry.value = undefined
    closeRename()
  }
})
watch(dialog, () => { dialogGeneration++ })
watch(() => props.state.incoming?.id, () => { dialogGeneration++; dialog.value = undefined })

function toggleRecipient(id: string) {
  const ids = recipients.value.ids
  recipients.value.select(ids.includes(id) ? ids.filter(selected => selected !== id) : [...ids, id])
}
function invalidateImport() {
  dropInside.value = false
  const requestId = importRequest.value
  if (!requestId) return
  importRequest.value = undefined
  void callProduct('cancelSelectionImport', { requestId }).catch(() => {})
}

async function importSelection(paths?: string[]) {
  if (paths?.length === 0 || importRequest.value || !props.active || props.sendBusy) return
  const requestId = crypto.randomUUID()
  importRequest.value = requestId
  try {
    if (paths) await callProduct('importDroppedPaths', { paths, requestId })
    else await callProduct('importClipboard', { requestId })
  }
  catch (error) {
    if (importRequest.value === requestId && !(error instanceof ProductActionError && error.code === 'drop_cancelled')) {
      emit('error', error instanceof Error ? error.message : String(error))
    }
  } finally { if (importRequest.value === requestId) importRequest.value = undefined }
}

onMounted(async () => {
  mounted = true
  try {
    const stop = await getCurrentWindow().onDragDropEvent(({ payload }) => {
      const target = dropTarget.value?.getBoundingClientRect()
      if (payload.type === 'leave' || !props.active || props.sendBusy || dialog.value || importRequest.value || !target) {
        dropInside.value = false
        return
      }
      const { x, y } = payload.position
      const scale = window.devicePixelRatio
      const inside = x / scale >= target.left && x / scale <= target.right && y / scale >= target.top && y / scale <= target.bottom
      dropInside.value = inside && payload.type !== 'drop'
      if (inside && payload.type === 'drop') void importSelection(payload.paths)
    })
    if (mounted) unlisten = stop
    else stop()
  } catch { /* The file picker remains available. */ }
})

onUnmounted(() => { mounted = false; dialogGeneration++; invalidateImport(); closeRename(); unlisten?.() })

async function pick(kind: string) {
  cancelNameClick()
  if (kind === 'clipboard') return importSelection()
  if (kind === 'text') {
    editing.value = undefined
    text.value = ''
    dialog.value = 'text'
    return
  }
  invalidateImport()
  await props.perform('selectFiles', { kind })
}

async function submit(action: string, args: Record<string, unknown>, onSuccess: () => void) {
  if (busy.value) return
  const generation = dialogGeneration
  busy.value = true
  try { if (await props.perform(action, args) && mounted && generation === dialogGeneration) onSuccess() }
  finally { if (mounted) busy.value = false }
}

function saveText() {
  const draft = text.value
  const file = editing.value
  if (!draft.trim()) return
  void submit(file ? 'editText' : 'addText', { text: draft, ...(file ? { fileId: file.id } : {}) }, () => {
    if (text.value !== draft || dialog.value !== 'text' || editing.value !== file) return
    text.value = ''
    dialog.value = undefined
  })
}

function cancelNameClick() {
  if (nameClickTimer !== undefined) window.clearTimeout(nameClickTimer)
  nameClickTimer = undefined
}

function closeRename(restoreFocus = false) {
  cancelNameClick()
  renameDraft.value = undefined
  if (restoreFocus) void nextTick(() => {
    if (!renameDraft.value && props.active) selectionList.value?.querySelector<HTMLButtonElement>('.selection-preview[aria-pressed="true"]')?.focus()
  })
}

async function editSelection(entry: SelectionEntry) {
  cancelNameClick()
  const file = entry.file
  if (!file) return
  selectedEntry.value = entry.key
  if (file.text) {
    editing.value = file
    text.value = file.text
    dialog.value = 'text'
    return
  }
  renameDraft.value = { key: entry.key, fileId: file.id, name: entry.name, saving: false }
  await nextTick()
  if (renameDraft.value?.key !== entry.key) return
  const input = selectionList.value?.querySelector<HTMLInputElement>('.selection-rename')
  input?.focus()
  input?.select()
}

function selectEntry(entry: SelectionEntry, event: MouseEvent) {
  cancelNameClick()
  if (selectedEntry.value !== entry.key) {
    closeRename()
    selectedEntry.value = entry.key
    return
  }
  if (event.detail !== 1 || !entry.file || entry.file.text || !(event.target instanceof Element) || !event.target.closest('.selection-name')) return
  // A second single click edits the name. Let a double-click open the item first.
  nameClickTimer = window.setTimeout(() => { void editSelection(entry) }, 500)
}

function openSelection(entry: SelectionEntry) {
  cancelNameClick()
  if (!entry.file) void props.perform('openSystemPath', { path: entry.path, directory: true })
  else if (entry.file.path) void props.perform('openSelected', { id: entry.file.id })
  else if (entry.file.text) void editSelection(entry)
}

function locateSelection(path: string) {
  cancelNameClick()
  void props.perform('openSystemPath', { path, directory: true })
}

function selectionIcon(entry: SelectionEntry) {
  if (!entry.file) return 'folder'
  if (entry.file.text) return 'text'
  return /^(image|video)\//.test(entry.file.mime || '') ? 'image' : 'file'
}

function removeSelection(entry: SelectionEntry) {
  if (selectedEntry.value === entry.key) closeRename()
  return entry.file ? props.perform('removeFile', { id: entry.file.id }) : props.perform('removeFiles', { ids: entry.ids })
}

function beginSend() {
  if (!files.value.length || busy.value || props.sendBusy || importRequest.value) return
  if (!onlineTargets.value.length) {
    emit('error', noTargetsMessage.value)
    return
  }
  if (onlineTargets.value.length === 1) {
    if (taskForId(onlineTargets.value[0].id)) { emit('error', t('CoreMessages.transferStillActive')); return }
    if (sendRecipients.value.length) { sendTo(sendRecipients.value); return }
  }
  dialog.value = 'recipients'
}

function sendTo(ids: string[]) {
  if (!props.state.ready || busy.value || props.sendBusy || !files.value.length || !ids.length) return
  const targets = onlineTargets.value.filter(target => ids.includes(target.id) && !taskForId(target.id))
  if (targets.length !== ids.length) return
  closeDialog()
  emit('send', targets.map(target => ({ peerId: target.id, alias: target.alias, total: selectionSize.value })))
}

async function saveRename() {
  const draft = renameDraft.value
  if (!draft || draft.saving || !draft.name.trim()) return
  draft.saving = true
  try {
    if (await props.perform('renameSelected', { fileId: draft.fileId, name: draft.name }) && renameDraft.value === draft) closeRename(true)
  } finally {
    draft.saving = false
  }
}

function connect() {
  const draft = host.value
  const draftPort = port.value
  if (!draft.trim()) return
  void submit('addPeer', { host: draft.trim(), port: draftPort || props.state.settings?.port }, () => {
    if (host.value === draft && port.value === draftPort && dialog.value === 'address') { host.value = ''; dialog.value = undefined }
  })
}

function choose(peer: Peer) {
  const transfer = taskFor(peer)
  if (transfer) { emit('task', transfer.id); return }
  if (!eligible(peer) || !props.state.ready || busy.value) return
  toggleRecipient(peer.id)
}

function closeDialog() {
  dialog.value = undefined
}
</script>

<template>
  <div class="send-scroll">
    <div class="desktop-content send-page">
      <section aria-labelledby="content-title">
        <h2 id="content-title">{{ t('PcSend.selection', '选择') }}</h2>
        <div class="selection-grid">
          <button v-for="item in picker" :key="item.name" type="button" class="selection-tile" :class="item.tint" :disabled="item.name === 'clipboard' && (!!importRequest || !!sendBusy)" @click="pick(item.name)">
            <span class="icon-tile"><DesktopIcon :name="item.name" /></span>{{ t(item.label) }}
          </button>
        </div>
      </section>
      <div v-if="state.desktopCapabilities?.fileDrop !== false" ref="dropTarget" class="file-drop" :class="{ 'drop-active': dropInside }" :aria-label="t('PcSend.dropFiles', '拖入文件或文件夹')">
        <span class="icon-tile blue"><DesktopIcon name="file" /></span>
        <div><strong role="status">{{ importRequest ? t('PcSend.dropPreparing', '正在添加文件…') : dropInside ? t('PcSend.dropRelease', '松开以选取文件') : t('PcSend.dropFiles', '拖入文件或文件夹') }}</strong><small>{{ t('PcSend.dropHint', '拖到此处，松开即可加入已选内容') }}</small></div>
      </div>

      <section v-if="files.length" class="selection-summary" aria-labelledby="selected-title">
        <header class="panel-heading">
          <div><h2 id="selected-title">{{ t('PcUi.selection', '已选内容') }}</h2><small>{{ t('Format.selectedFiles', '', { count: selectionEntries.length, size: formatSize(selectionSize) }) }}</small></div>
          <button type="button" class="text-button" :aria-label="t('PcSend.clearSelection', '清空选择')" @click="closeRename(); invalidateImport(); perform('clearFiles')">{{ t('Common.clear', '清空') }}</button>
        </header>
        <ul ref="selectionList" class="selection-list">
          <li v-for="entry in selectionEntries" :key="entry.key" class="selection-preview-row" :class="{ chosen: selectedEntry === entry.key }">
            <form v-if="renameDraft?.key === entry.key" class="selection-preview" @submit.prevent="saveRename">
              <span class="icon-tile blue"><DesktopIcon :name="selectionIcon(entry)" /></span>
              <div class="grow">
                <input v-model="renameDraft.name" class="selection-rename" :aria-label="t('PcUi.rename', '重命名')" :readonly="renameDraft.saving" @keydown.esc.stop.prevent="closeRename(true)">
                <small>{{ formatSize(entry.size) }}</small>
              </div>
            </form>
            <button v-else type="button" class="selection-preview" :aria-pressed="selectedEntry === entry.key"
              @click="selectEntry(entry, $event)" @dblclick="openSelection(entry)" @keydown.enter.prevent="openSelection(entry)" @keydown.f2.prevent="editSelection(entry)">
              <span class="icon-tile" :class="entry.file ? 'blue' : 'orange'"><DesktopIcon :name="selectionIcon(entry)" /></span>
              <span class="grow"><span class="selection-name ellipsize" :title="entry.file ? entry.name : entry.path">{{ entry.file?.clipboardKind && entry.file.text ? entry.file.text : entry.name }}</span><small>{{ entry.file?.clipboardKind ? t('Send.clipboard') + ' · ' : '' }}{{ formatSize(entry.size) }}</small></span>
            </button>
            <button v-if="renameDraft?.key === entry.key" type="button" class="icon-button blue" :aria-label="t('Library.save', '保存')" :title="t('Library.save', '保存')" :disabled="renameDraft.saving || !renameDraft.name.trim()" @click="saveRename"><DesktopIcon name="check" /></button>
            <button v-else-if="entry.file" type="button" class="icon-button" :aria-label="t(entry.file.text ? 'PcSend.edit' : 'PcUi.rename', '编辑')" :title="t(entry.file.text ? 'PcSend.edit' : 'PcUi.rename', '编辑')" @click="editSelection(entry)"><DesktopIcon name="edit" /></button>
            <button v-if="entry.file?.path && !entry.file.text" type="button" class="text-button selection-locate" @click="locateSelection(entry.file.path)">{{ t('PcSend.revealFile', '在文件夹中显示') }}</button>
            <button type="button" class="icon-button" :aria-label="t('PcUi.remove', '移除')" :title="t('PcUi.remove', '移除')" @click="removeSelection(entry)"><DesktopIcon name="close" /></button>
          </li>
        </ul>
      </section>

      <section v-if="state.browserPeers?.length || files.length" aria-labelledby="browsers-title">
        <h2 id="browsers-title">{{ t('Send.browserDevices') }}</h2>
        <p v-if="!state.browserPeers?.length" class="discovery-status">{{ t('Send.browserWaiting') }}</p>
        <ul v-else class="peer-list">
          <li v-for="peer in state.browserPeers" :key="peer.id" class="peer-card">
            <button type="button" class="peer-target" :disabled="!taskForId(peer.id) && (hasClipboard || !files.length || busy || sendBusy || !state.ready)"
              @click="taskForId(peer.id) ? emit('task', taskForId(peer.id)!.id) : emit('send-browser', { peerId: peer.id, alias: t('CoreMessages.browserRecipient'), total: selectionSize })">
              <span class="icon-tile blue"><DesktopIcon name="link" /></span>
              <span class="grow"><strong>{{ t('CoreMessages.browserRecipient') }} · {{ peer.code }}</strong><small>{{ peer.ip }}</small></span>
              <span>{{ t(taskForId(peer.id) ? 'Common.details' : 'Common.send', taskForId(peer.id) ? '查看' : '发送') }}</span>
            </button>
          </li>
        </ul>
      </section>

      <section class="nearby-devices" aria-labelledby="devices-title">
        <div class="panel-heading device-toolbar">
          <h2 id="devices-title">{{ t('PcSend.nearbyDevices', '局域网内设备') }}</h2>
          <div class="device-actions">
            <button type="button" class="icon-button blue" :class="{ 'discovery-spinning': discovering && state.settings?.animations }" :disabled="discovering" :title="t(discovering ? 'Send.refreshing' : 'PcSend.refresh')" :aria-label="t(discovering ? 'Send.refreshing' : 'PcSend.refresh')" @click="perform('discover')"><DesktopIcon name="refresh" /></button>
            <button type="button" class="icon-button blue" :title="t('PcSend.manualAddress', '手动添加设备')" :aria-label="t('PcSend.manualAddress', '手动添加设备')" @click="dialog = 'address'"><DesktopIcon name="link" /></button>
          </div>
        </div>
        <p class="discovery-status" :class="{ danger: !discovering && state.lastError }" aria-live="polite">{{ discovering ? t('Status.discovering') : state.lastError || productStatus(state) }}</p>
        <div v-if="!visiblePeers.length" class="device-empty">
          <DesktopIcon name="monitor" />
          <div><p>{{ t('PcSend.noDevices', '暂未发现局域网内设备') }}</p><small>{{ t('Send.sameNetworkHint') }}</small></div>
        </div>
        <ul v-else class="peer-list">
          <li v-for="peer in visiblePeers" :key="peer.id" class="peer-card" :class="{ chosen: selected.includes(peer.id) }">
            <button type="button" class="peer-target" :aria-pressed="taskFor(peer) ? undefined : selected.includes(peer.id)" :disabled="!taskFor(peer) && (!eligible(peer) || !state.ready || busy)" @click="choose(peer)">
              <PeerDeviceIcon :peer="peer" />
              <span class="grow"><span class="peer-heading"><strong class="ellipsize">{{ peerName(peer) }}</strong><span class="badge presence" :class="{ online: peer.online }">{{ t(peer.online ? 'Send.deviceOnline' : 'Send.deviceOffline', peer.online ? '在线' : '离线') }}</span></span>
                <span v-if="taskFor(peer)" class="peer-transfer">
                  <small :class="{ danger: ['failed', 'rejected'].includes(taskFor(peer)!.status) }">{{ transferStatus(taskFor(peer)!.status, state.language) }} · {{ transferPercent(taskFor(peer)!) }}%</small>
                  <strong v-if="hasTransferRate(taskFor(peer)!)" class="transfer-rate-value" data-peer-transfer-rate>{{ formatTransferRate(rates?.get(taskFor(peer)!.id) ?? 0, state.language) }}</strong>
                  <span class="peer-progress"><span :style="{ width: `${transferPercent(taskFor(peer)!)}%` }" /></span>
                </span>
                <small v-else>{{ peer.model || t(['mobile', 'tablet'].includes(peer.deviceType || '') ? 'PcSend.mobileDevice' : 'PcSend.computer') }}</small>
              </span>
              <span v-if="peer.online && !taskFor(peer)" class="peer-checkbox" :class="{ checked: selected.includes(peer.id) }" aria-hidden="true"><DesktopIcon v-if="selected.includes(peer.id)" name="check" /></span>
            </button>
          </li>
        </ul>
        <div class="send-help">
          <button type="button" class="soft-button" @click="emit('troubleshoot')">{{ t('PcSend.troubleshoot', '设备无法互相发现？') }}</button>
        </div>
      </section>
    </div>
  </div>

  <div v-if="files.length" class="send-action-bar">
    <div class="desktop-content send-action-content">
      <button type="button" class="primary send-chosen" :disabled="busy || sendBusy || !!importRequest || (sendRecipients.length > 0 && !state.ready)" @click="beginSend">
        <span v-if="implicitRecipient" class="ellipsize" :title="implicitRecipient.alias">{{ t('PcSend.sendToDevice', '发送到此设备') }} · {{ implicitRecipient.alias }}</span>
        <template v-else-if="sendRecipients.length">{{ t('PcSend.sendSelected', '', { count: sendRecipients.length }) }}</template>
        <template v-else>{{ t('Common.send', '发送') }}</template>
      </button>
    </div>
  </div>

  <DesktopDialog v-if="dialog === 'recipients'" :title="t('Send.selectDevice')" :close-label="t('PcUi.close')" @close="closeDialog">
    <form class="desktop-form" @submit.prevent="sendTo(selected)">
      <p v-if="!onlineTargets.length" role="status">{{ noTargetsMessage }}</p>
      <ul v-else class="peer-list recipient-options">
        <li v-for="target in onlineTargets" :key="target.id" class="peer-card" :class="{ chosen: selected.includes(target.id) }">
          <label class="recipient-option">
            <PeerDeviceIcon v-if="target.peer" :peer="target.peer" />
            <span v-else class="icon-tile blue"><DesktopIcon name="link" /></span>
            <span class="grow"><strong class="ellipsize">{{ target.alias }}</strong><small>{{ target.ip }}</small></span>
            <input type="checkbox" :aria-label="target.alias" :checked="selected.includes(target.id)" :disabled="!!taskForId(target.id) || !state.ready" @change="toggleRecipient(target.id)">
          </label>
        </li>
      </ul>
      <button class="primary" type="submit" :disabled="!selected.length || !files.length || !state.ready || busy || sendBusy">{{ selected.length ? t('PcSend.sendSelected', '', { count: selected.length }) : t('Common.send') }}</button>
    </form>
  </DesktopDialog>
  <DesktopDialog v-if="dialog === 'text'" :title="editing ? t('Send.editText', '编辑文本') : t('Send.sendText', '发送文本')" :close-label="t('PcUi.close', '关闭')" @close="closeDialog">
    <form class="desktop-form" @submit.prevent="saveText">
      <label for="send-text">{{ t('Send.enterTextOrALink', '输入文本或链接') }}<textarea id="send-text" v-model="text" rows="7" required data-autofocus /></label>
      <button class="primary" type="submit" :disabled="!text.trim() || busy">{{ editing ? t('Library.save', '保存') : t('Send.addToSelection', '添加到选择') }}</button>
    </form>
  </DesktopDialog>
  <DesktopDialog v-if="dialog === 'address'" :title="t('Send.addADevice')" :close-label="t('PcUi.close', '关闭')" @close="closeDialog">
    <form class="desktop-form address-form" @submit.prevent="connect">
      <p>{{ t('Send.manualAddressHint') }}</p>
      <label>IP / Host / #ID<input v-model="host" type="text" required data-autofocus></label>
      <label>{{ t('Send.port', '端口') }}<input v-model.number="port" type="number" min="1" max="65535" :placeholder="String(state.settings?.port ?? '')"></label>
      <button class="primary" type="submit" :disabled="!host.trim() || busy">{{ t('Send.connectAndAdd', '连接并添加') }}</button>
      <p>{{ t('Send.recentConnections') }}</p>
      <button v-for="recent in state.recentHosts" :key="recent" type="button" @click="host = recent">{{ recent }}</button>
      <button type="button" @click="perform('clearRecentHost')">{{ t('Send.clearRecentConnections') }}</button>
    </form>
  </DesktopDialog>
</template>
