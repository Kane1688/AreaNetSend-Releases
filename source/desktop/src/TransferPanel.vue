<script setup lang="ts">
import { computed, onUnmounted, ref, watch } from 'vue'
import DesktopIcon from './DesktopIcon.vue'
import { callProduct, formatSize, groupTransferFiles, ProductActionError, summarizeTransferFiles, transferActive, transferStatus, useAutomaticReceive, type IncomingOffer, type Peer, type ProductAction, type SharedFile, type Transfer } from './product'
import { translate } from './locale'
import { formatTransferRate, hasTransferRate, type TransferRates } from './transfer-rate'

type Task = Transfer & { peerId?: string; startedAt?: number }
type Device = Peer & { deviceType?: string }
type Direction = 'send' | 'receive'
type TransferFile = Transfer['files'][number]

const props = withDefaults(defineProps<{
  tasks: Task[]
  incoming?: IncomingOffer | null
  taskId?: string
  perform: ProductAction
  language?: string
  alias?: string
  peers?: Device[]
  rates?: TransferRates
  quickSave?: boolean
}>(), { quickSave: undefined })
const emit = defineEmits<{
  openTask: [id: string]
  retry: [task: Transfer]
  finish: [id: string]
  back: [direction?: Direction]
  error: [message: string]
}>()
const t = (key: string, fallback = '', values?: Record<string, string | number>) => translate(props.language, key, fallback, values)
const clipboardText = (file: SharedFile) => file.clipboardKind === 'text' || file.clipboardKind === 'url'
const fileLabel = (file: SharedFile, name = file.name) => clipboardText(file) ? file.text || t('Send.clipboard') : name
const { saving: savingQuickSave, update: setAutomaticReceive } = useAutomaticReceive(() => props.quickSave, props.perform)

const task = computed(() => props.tasks.find(item => item.id === props.taskId))
const sortedTasks = computed(() => [...props.tasks]
  .sort((a, b) => Number(transferActive(b)) - Number(transferActive(a)) || (b.startedAt ?? 0) - (a.startedAt ?? 0))
  .map(item => ({ item, progress: summarizeTransferFiles(item.files) })))
const taskPeer = computed(() => props.peers?.find(peer => peer.id === task.value?.peerId))
const taskProgress = computed(() => summarizeTransferFiles(task.value?.files ?? []))
const taskPercent = computed(() => {
  const { count, finished, bytes, total } = taskProgress.value
  return count > 1 ? percent(finished, count) : percent(bytes, total)
})
const taskGroups = computed(() => groupTransferFiles(task.value?.files ?? [], item => item.file, task.value?.direction === 'send').map(group => ({
  ...group, ...summarizeTransferFiles(group.items),
  failed: group.items.some(item => item.status === 'failed' || item.status === 'rejected'),
  active: group.items.some(item => item.status === 'sending' || item.status === 'receiving'),
})))
const receivedFiles = computed(() => task.value?.direction === 'receive' && task.value.files.some(file => file.status === 'finished' && !!file.path))
const removing = ref<string>()

const selectedIds = ref(new Set<string>())
const incomingFolders = ref(new Set<string>())
const taskFolders = ref(new Set<string>())
const optionsOpen = ref(false)
const drafts = ref<Record<string, string>>(Object.create(null))
const prefix = ref('')
const padZero = ref(true)
const sortNames = ref(false)
const expandedMessage = ref('')
const incomingPending = ref('')
const invalidNameIds = ref(new Set<string>())
const incomingErrorCode = ref('')
let alive = true
let incomingGeneration = 0
let incomingRequest = 0
const incomingError = computed(() => {
  const keys: Record<string, string> = { invalid_prefix: 'invalidNamePrefix', invalid_mode: 'invalidNameMode', invalid_selection: 'invalidReceiveSelection' }
  const key = keys[incomingErrorCode.value]
  return key ? t(`Validation.${key}`) : ''
})
const incomingTotal = computed(() => props.incoming?.files.reduce((sum, file) => sum + file.size, 0) ?? 0)
const incomingGroups = computed(() => groupTransferFiles(props.incoming?.files ?? [], file => file).map(group => ({
  ...group, selected: group.items.filter(file => selectedIds.value.has(file.id)).length,
})))
const effectiveSelectedIds = computed(() => props.incoming?.files.filter(file => selectedIds.value.has(file.id)).map(file => file.id) ?? [])
const allSelected = computed(() => effectiveSelectedIds.value.length === props.incoming?.files.length)

watch(() => props.incoming?.id, () => {
  incomingGeneration++
  selectedIds.value = new Set(props.incoming?.files.map(file => file.id))
  incomingFolders.value.clear()
  optionsOpen.value = false
  drafts.value = Object.create(null)
  prefix.value = ''
  padZero.value = true
  sortNames.value = false
  expandedMessage.value = ''
  incomingPending.value = ''
  invalidNameIds.value = new Set()
  incomingErrorCode.value = ''
}, { immediate: true })
watch(() => props.taskId, () => taskFolders.value.clear())
onUnmounted(() => { alive = false; incomingGeneration++; incomingRequest++ })

function direction(value: Task): Direction { return value.direction === 'send' ? 'send' : 'receive' }
function status(value: string) {
  const aliases: Record<string, string> = { completed: 'finished', pending: 'waiting', preparing: 'hashing', transferring: 'sending', uploading: 'sending' }
  return transferStatus(aliases[value] ?? value, props.language)
}
function title(value: Task) {
  if (['finished', 'completed'].includes(value.status)) {
    return direction(value) === 'send' ? t('PcTransfer.completedSending', '发送完成') : t('PcTransfer.completedReceiving', '接收完成')
  }
  if (!transferActive(value)) return status(value.status)
  return direction(value) === 'send' ? t('PcTransfer.sendTitle', '发送文件') : t('PcTransfer.receiveTitle', '接收文件')
}
const sizeLabel = formatSize
function percent(completed: number, total: number) { return total > 0 ? Math.max(0, Math.min(100, completed * 100 / total)) : 0 }
function completedLabel({ finished, count }: { finished: number; count: number }) {
  return t('PcTransfer.completedCount', '已完成 {completed} / {total} 项', { completed: finished, total: count })
}
function progressLabel(progress: ReturnType<typeof summarizeTransferFiles>, bytes = progress.bytes, total = progress.total) {
  return progress.count > 1 ? completedLabel(progress) : `${sizeLabel(bytes)} / ${sizeLabel(total)}`
}
function fileGlyph(file: SharedFile & { mime?: string }) {
  return file.text ? 'text' : file.mime?.startsWith('image/') ? 'image' : 'file'
}
function deviceGlyph(peer?: Device) {
  if (peer?.deviceType === 'mobile' || peer?.deviceType === 'tablet') return 'phone'
  return peer?.deviceType === 'desktop' ? 'monitor' : 'device'
}
function canOpenFile(value: Task, file: TransferFile) {
  return direction(value) === 'receive' && file.status === 'finished' && !!file.path
}
function retryable(value: Task) { return value.retryable ?? (direction(value) === 'send' && ['failed', 'rejected', 'cancelled'].includes(value.status)) }

function chooseAll() {
  selectedIds.value = allSelected.value ? new Set() : new Set(props.incoming?.files.map(file => file.id))
}

function chooseFolder(files: SharedFile[], selected: boolean) {
  for (const file of files) {
    if (selected) selectedIds.value.add(file.id)
    else selectedIds.value.delete(file.id)
  }
}

function toggleFolder(folders: Set<string>, key: string) {
  if (!folders.delete(key)) folders.add(key)
}

async function changeIncoming(action: string, extra: Record<string, unknown> = {}) {
  const offerId = props.incoming?.id
  if (!alive || !offerId || incomingPending.value) return false
  const generation = incomingGeneration
  const request = ++incomingRequest
  incomingPending.value = action
  invalidNameIds.value = new Set()
  incomingErrorCode.value = ''
  try {
    await callProduct(action, { offerId, ...extra })
    return alive && (!props.incoming || props.incoming.id === offerId) && request === incomingRequest
  } catch (error) {
    if (!alive || props.incoming?.id !== offerId || incomingGeneration !== generation || request !== incomingRequest) return false
    if (error instanceof ProductActionError) {
      invalidNameIds.value = new Set(error.invalidIds)
      for (const group of incomingGroups.value) {
        if (group.folder && group.items.some(file => invalidNameIds.value.has(file.id))) incomingFolders.value.add(group.key)
      }
      incomingErrorCode.value = error.code || ''
      if (error.invalidIds.length || error.code === 'invalid_selection') optionsOpen.value = true
      if (!error.invalidIds.length && !['invalid_prefix', 'invalid_mode', 'invalid_selection'].includes(error.code || '')) emit('error', error.message)
    } else emit('error', error instanceof Error ? error.message : String(error))
    return false
  } finally { if (alive && incomingGeneration === generation && request === incomingRequest) incomingPending.value = '' }
}

function editIncomingName(fileId: string, event: Event) {
  if (incomingPending.value) return
  drafts.value[fileId] = (event.target as HTMLInputElement).value
  invalidNameIds.value.delete(fileId)
  incomingErrorCode.value = ''
}

async function replaceNames(mode: 'counter' | 'random' | 'reset') {
  const offerId = props.incoming?.id
  const action = mode === 'reset' ? 'resetIncomingNames' : 'renameIncomingBatch'
  const changed = await changeIncoming(action, mode === 'reset' ? {} : { mode, prefix: prefix.value, padZero: padZero.value, sortFirst: sortNames.value })
  if (changed && props.incoming?.id === offerId) { drafts.value = Object.create(null); incomingGeneration++ }
}

function confirmIncoming() {
  const selected = effectiveSelectedIds.value
  if (selected.length) return changeIncoming('confirmIncomingNames', { selectedIds: selected, names: { ...drafts.value } })
}

async function rejectIncoming() {
  const offerId = props.incoming?.id
  if (!offerId || incomingPending.value) return
  // The offer stays in front while its rejection is pending; retain the intended return page
  // even when the shared state removes the offer before the asynchronous reply arrives.
  emit('back', 'receive')
  if (await changeIncoming('rejectIncoming') && (!props.incoming || props.incoming.id === offerId)) emit('back', 'receive')
}

async function removeRecord(id: string) {
  if (await props.perform('removeTransferRecord', { id })) removing.value = undefined
}

defineExpose({ confirmIncoming, rejectIncoming })
</script>

<template>
  <section v-if="incoming" class="transfer-page" aria-labelledby="incoming-title" data-transfer-view="incoming">
    <div class="transfer-scroll" data-transfer-scroll>
      <div class="transfer-bound incoming-body">
        <h2 id="incoming-title">{{ t('Receive.incomingTransfer', '收到传输请求') }}</h2>
        <div class="incoming-sender">
          <DesktopIcon :name="deviceGlyph(incoming.peer)" class="transfer-icon sender-icon" />
          <div class="transfer-text">
            <p class="ellipsis" :title="incoming.peer.alias">{{ incoming.peer.alias }}</p>
            <span v-if="incoming.peer.model" class="transfer-caption ellipsis" :title="incoming.peer.model">{{ incoming.peer.model }}</span>
          </div>
        </div>
        <p class="transfer-caption summary-line">{{ t('Format.selectedFiles', '{count} 项 · {size}', { count: incomingGroups.length, size: sizeLabel(incomingTotal) }) }}</p>
        <p v-if="incoming.files.some(file => file.clipboardKind && selectedIds.has(file.id))" class="transfer-caption">{{ t('Send.clipboardReceiveHint') }}</p>
        <div class="incoming-toggle"><button type="button" class="task-button" :aria-expanded="optionsOpen" :disabled="!!incomingPending" @click="optionsOpen = !optionsOpen">{{ optionsOpen ? t('Receive.hideReceiveOptions', '收起接收选项') : t('PcIncoming.options', '接收选项') }}</button></div>

        <div v-if="optionsOpen" class="task-card incoming-options">
          <strong>{{ t('PcIncoming.saveTo', '保存位置') }}</strong>
          <p class="transfer-caption directory-value">{{ incoming.destination || t('Settings.defaultDownloadFolder', '默认下载目录') }}</p>
          <div><button type="button" class="task-button" :disabled="!!incomingPending" @click="changeIncoming('chooseIncomingDirectory')">{{ t('Receive.changeSaveLocation', '更改本次保存位置') }}</button></div>
          <strong class="batch-title">{{ t('PcIncoming.batchRename', '批量重命名') }}</strong>
          <label class="incoming-field"><span>{{ t('Receive.batchNamePrefix', '批量命名前缀') }}</span><input v-model="prefix" type="text" :disabled="!!incomingPending" @input="incomingErrorCode = ''"></label>
          <p v-if="incomingError" class="transfer-error" role="alert">{{ incomingError }}</p>
          <label class="option-check"><input v-model="padZero" type="checkbox" :disabled="!!incomingPending"> {{ t('Receive.padNumbers', '序号补零') }}</label>
          <label class="option-check"><input v-model="sortNames" type="checkbox" :disabled="!!incomingPending"> {{ t('Receive.sortNamesBeforeNumbering', '按文件名排序编号') }}</label>
          <div class="task-actions batch-actions">
            <button type="button" class="task-button" :disabled="!!incomingPending" @click="replaceNames('counter')">{{ t('Receive.renameByCounter', '按序号批量命名') }}</button>
            <button type="button" class="task-button" :disabled="!!incomingPending" @click="replaceNames('random')">{{ t('Receive.randomizeNames', '随机命名') }}</button>
            <button type="button" class="task-button" :disabled="!!incomingPending" @click="replaceNames('reset')">{{ t('Receive.resetNames', '恢复原始名称') }}</button>
          </div>
        </div>

        <div class="incoming-selection">
          <p class="transfer-caption summary-line">{{ t('PcIncoming.selected', '已选择 {selected} / {total} 项', { selected: incomingGroups.filter(group => group.selected).length, total: incomingGroups.length }) }}</p>
          <button type="button" class="task-button" :disabled="!!incomingPending" @click="chooseAll">{{ allSelected ? t('PcIncoming.selectNone', '取消全选') : t('PcIncoming.selectAll', '全选') }}</button>
        </div>

        <ul class="task-items">
          <template v-for="group in incomingGroups" :key="group.key">
            <li v-if="group.folder" class="task-card" data-transfer-folder>
              <div class="task-row incoming-file">
                <input type="checkbox" :checked="group.selected === group.items.length" :indeterminate.prop="group.selected > 0 && group.selected < group.items.length" :disabled="!!incomingPending" :aria-label="group.name" @change="chooseFolder(group.items, group.selected !== group.items.length)">
                <DesktopIcon name="folder" class="transfer-icon file-icon" />
                <span class="transfer-text"><span class="ellipsis" :title="group.name">{{ group.name }}</span><span class="transfer-caption">{{ t('PcIncoming.fileSummary', '{count} 个文件 · {size}', { count: group.items.length, size: sizeLabel(group.size) }) }}</span></span>
                <button type="button" class="task-button folder-toggle" :aria-expanded="incomingFolders.has(group.key)" @click="toggleFolder(incomingFolders, group.key)">{{ incomingFolders.has(group.key) ? t('Records.collapse', '收起') : t('Records.expand', '展开') }}</button>
              </div>
            </li>
            <template v-if="!group.folder || incomingFolders.has(group.key)">
              <li v-for="file in group.items" :key="file.id" class="task-card" :class="{ 'task-folder-member': group.folder }" data-transfer-file>
                <label class="task-row incoming-file">
                  <input v-model="selectedIds" type="checkbox" :value="file.id" :disabled="!!incomingPending" :aria-label="fileLabel(file)">
                  <span class="transfer-text"><span class="ellipsis" :title="fileLabel(file, drafts[file.id])">{{ fileLabel(file, drafts[file.id]) }}</span><span class="transfer-caption">{{ file.clipboardKind ? t('Send.clipboard') + ' · ' : '' }}{{ sizeLabel(file.size) }}</span></span>
                </label>
                <template v-if="file.text">
                  <p class="incoming-message">{{ expandedMessage === file.id ? file.text : file.text.slice(0, 1000) }}</p>
                  <div class="task-actions">
                    <button v-if="file.text.length > 1000" type="button" class="task-button" @click="expandedMessage = expandedMessage === file.id ? '' : file.id">{{ expandedMessage === file.id ? t('Common.collapseText', '收起文本') : t('Common.viewFullText', '查看完整文本') }}</button>
                    <button type="button" class="task-button" @click="perform('copy', { text: file.text })">{{ t('Common.copyText', '复制文本') }}</button>
                  </div>
                </template>
                <label v-if="optionsOpen && !clipboardText(file)" class="incoming-field file-field"><span>{{ t('Receive.saveAs', '保存文件名') }}</span><input :value="drafts[file.id] ?? file.name" type="text" :disabled="!!incomingPending" :aria-invalid="invalidNameIds.has(file.id)" @input="editIncomingName(file.id, $event)"><small v-if="invalidNameIds.has(file.id)" class="transfer-error" role="alert">{{ t('Validation.invalidFilename') }}</small></label>
              </li>
            </template>
          </template>
        </ul>
      </div>
    </div>
    <footer class="transfer-bound incoming-footer" data-transfer-footer>
      <label class="option-check incoming-auto-receive">
        <input type="checkbox" :checked="quickSave" :disabled="quickSave === undefined || savingQuickSave || !!incomingPending" @change="setAutomaticReceive">
        <span>{{ t('Settings.quickSaveAcceptAllDevices') }}</span>
      </label>
      <p v-if="incomingPending === 'confirmIncomingNames'" class="transfer-caption" role="status">{{ t('Receive.preparingToReceive', '正在准备接收…') }}</p>
      <div class="task-actions">
        <button type="button" class="task-button" :disabled="!!incomingPending" @click="rejectIncoming">{{ t('Receive.decline', '拒绝') }}</button>
        <button type="button" class="task-button primary" :disabled="!effectiveSelectedIds.length || !!incomingPending" @click="confirmIncoming">{{ t('Receive.acceptSelectedFiles', '接收所选文件') }}</button>
      </div>
    </footer>
  </section>

  <section v-else-if="task" class="transfer-page" aria-labelledby="transfer-title" data-transfer-view="detail" :data-transfer-status="task.status">
    <header class="transfer-bound task-header" data-transfer-header>
      <div class="task-heading"><DesktopIcon :name="direction(task)" class="transfer-icon" /><h2 id="transfer-title" class="ellipsis">{{ title(task) }}</h2><span class="transfer-caption">{{ t('Format.selectedFiles', '{count} 项 · {size}', { count: taskGroups.length, size: sizeLabel(taskProgress.total) }) }}</span></div>
      <div class="task-route" data-transfer-route>
        <template v-for="(ownDevice, index) in [direction(task) === 'send', direction(task) === 'receive']" :key="index">
          <DesktopIcon v-if="index" name="chevron" class="transfer-icon route-chevron" />
          <div class="task-endpoint">
            <DesktopIcon :name="ownDevice ? 'monitor' : deviceGlyph(taskPeer)" class="transfer-icon" />
            <div class="transfer-text">
              <p class="ellipsis" :title="ownDevice ? alias : task.peerAlias">{{ ownDevice ? alias || t('Receive.myDevice', '我的设备') : task.peerAlias }}</p>
              <p class="transfer-caption ellipsis">{{ ownDevice ? t('Receive.myDevice', '我的设备') : (direction(task) === 'send' ? t('PcTransfer.receiver', '接收方') : t('PcTransfer.sender', '发送方')) + (taskPeer?.model ? ` · ${taskPeer.model}` : '') }}</p>
            </div>
          </div>
        </template>
      </div>
    </header>
    <div class="transfer-scroll" data-transfer-scroll>
      <div class="transfer-bound">
        <p v-if="task.error" class="task-card transfer-error">{{ task.error }}</p>
        <ul class="task-items">
          <template v-for="group in taskGroups" :key="group.key">
            <li v-if="group.folder" class="task-card" data-transfer-folder>
              <div class="task-row">
                <DesktopIcon name="folder" class="transfer-icon file-icon" />
                <div class="transfer-text"><p class="ellipsis" :title="group.name">{{ group.name }}</p><p class="transfer-caption" :class="{ 'transfer-error': group.failed }">{{ sizeLabel(group.total) }} · {{ group.failed ? status('failed') : group.count ? completedLabel(group) : status('skipped') }}</p></div>
                <button type="button" class="task-button folder-toggle" :aria-expanded="taskFolders.has(group.key)" @click="toggleFolder(taskFolders, group.key)">{{ taskFolders.has(group.key) ? t('Records.collapse', '收起') : t('Records.expand', '展开') }}</button>
              </div>
              <div v-if="group.active" class="task-progress file-progress" role="progressbar" :aria-label="group.name" :aria-valuenow="Math.floor(percent(group.finished, group.count))"><span :style="{ width: `${percent(group.finished, group.count)}%` }" /></div>
            </li>
            <template v-if="!group.folder || taskFolders.has(group.key)">
              <li v-for="file in group.items" :key="file.file.id" class="task-card" :class="{ 'task-folder-member': group.folder }" data-transfer-file>
                <div class="task-row">
                  <DesktopIcon :name="fileGlyph(file.file)" class="transfer-icon file-icon" />
                  <div class="transfer-text">
                    <p class="ellipsis" :title="fileLabel(file.file)">{{ fileLabel(file.file) }}</p>
                    <p class="transfer-caption ellipsis" :class="{ 'transfer-error': file.status === 'failed' || file.status === 'rejected' }">{{ sizeLabel(file.file.size) }} · {{ status(file.status) }}</p>
                  </div>
                  <button v-if="file.status === 'finished' && file.file.text" type="button" class="task-button" @click="perform('copy', { text: file.file.text })">{{ t('Common.copyText', '复制文本') }}</button>
                  <button v-else-if="canOpenFile(task, file)" type="button" class="task-button open-file" @click="perform('openTransferFile', { id: task.id, fileId: file.file.id })">{{ t('PcTransfer.openFile', '打开') }}</button>
                </div>
                <div v-if="file.status === 'sending' || file.status === 'receiving'" class="task-progress file-progress" role="progressbar" :aria-label="file.file.name" :aria-valuenow="Math.floor(percent(file.bytes, file.file.size))"><span :style="{ width: `${percent(file.bytes, file.file.size)}%` }" /></div>
                <p v-if="file.error" class="transfer-error file-error">{{ file.error }}</p>
              </li>
            </template>
          </template>
        </ul>
        <p v-if="retryable(task)" class="transfer-caption">{{ t('PcTransfer.retryHint', '只重试未完成的文件。') }}</p>
      </div>
    </div>
    <footer class="transfer-bound task-footer" :class="{ 'task-footer-active': transferActive(task) }" data-transfer-footer>
      <div class="task-totals transfer-caption">
        <span class="ellipsis">{{ transferActive(task) || taskProgress.count > 1 ? status(task.status) : completedLabel(taskProgress) }}</span>
        <span>{{ progressLabel(taskProgress) }}</span>
      </div>
      <strong v-if="hasTransferRate(task)" class="task-rate transfer-rate-value" data-transfer-rate>{{ formatTransferRate(rates?.get(task.id) ?? 0, language) }}</strong>
      <div v-if="transferActive(task)" class="task-progress" role="progressbar" :aria-label="task.peerAlias" :aria-valuenow="Math.floor(taskPercent)"><span :style="{ width: `${taskPercent}%` }" /></div>
      <div class="task-actions detail-actions">
        <button v-if="receivedFiles" type="button" class="task-button" @click="perform('openTransferDirectory', { id: task.id })">{{ t('PcTransfer.openFolder', '打开文件夹') }}</button>
        <button v-if="retryable(task)" type="button" class="task-button primary" @click="emit('retry', task)">{{ t('Transfer.retryTransfer', '重试传输') }}</button>
        <button v-if="transferActive(task)" type="button" class="task-button" @click="emit('back', direction(task))">{{ t('PcTransfer.keepTransferring', '返回') }}</button>
        <span class="final-action">
          <button v-if="transferActive(task)" type="button" class="task-button" @click="perform('cancelTransfer', { id: task.id })">{{ t('Transfer.cancelTransfer', '取消传输') }}</button>
          <button v-else type="button" class="task-button" :class="{ primary: !retryable(task) }" @click="emit('finish', task.id)">{{ t('PcTransfer.done', '完成') }}</button>
        </span>
      </div>
    </footer>
  </section>

  <section v-else class="transfer-page" aria-labelledby="tasks-title" data-transfer-view="list">
    <div class="transfer-scroll" data-transfer-scroll>
      <div class="transfer-bound task-list">
        <header class="task-list-title"><button type="button" class="icon-button" :aria-label="t('Library.back')" @click="emit('back')"><DesktopIcon name="back" /></button><h2 id="tasks-title">{{ t('PcUi.activeTransfers', '传输任务') }}</h2></header>
        <ul class="task-items">
          <li v-for="{ item, progress } in sortedTasks" :key="item.id" class="task-list-entry" :data-transfer-status="item.status">
            <div class="task-card task-list-card">
              <button type="button" class="task-list-link" @click="emit('openTask', item.id)">
                <DesktopIcon :name="direction(item)" class="transfer-icon list-icon" />
                <span class="transfer-text">
                  <span class="task-peer ellipsis" :title="item.peerAlias">{{ item.peerAlias }}</span>
                  <span class="transfer-caption ellipsis">{{ status(item.status) }} · {{ progressLabel(progress, item.transferredBytes, item.totalBytes) }}</span>
                  <strong v-if="hasTransferRate(item)" class="transfer-rate-value" data-task-list-rate>{{ formatTransferRate(rates?.get(item.id) ?? 0, language) }}</strong>
                </span>
                <DesktopIcon name="chevron" class="transfer-icon list-chevron" />
              </button>
              <button v-if="!transferActive(item)" type="button" class="task-remove" :aria-label="t('Records.removeRecordTitle', '删除记录')" :title="t('Records.removeRecordTitle', '删除记录')" @click="removing = item.id"><DesktopIcon name="remove" class="transfer-icon" /></button>
            </div>
            <div v-if="removing === item.id" class="task-actions remove-confirm">
              <span>{{ t('Records.removeRecordTitle', '删除记录') }}</span>
              <button type="button" class="task-button" @click="removing = undefined">{{ t('Library.cancel', '取消') }}</button>
              <button type="button" class="task-button" @click="removeRecord(item.id)">{{ t('Records.confirmDelete', '确认删除') }}</button>
            </div>
          </li>
        </ul>
      </div>
    </div>
  </section>
</template>

<style scoped>
.transfer-page { display: flex; flex: 1 1 auto; flex-direction: column; min-width: 0; min-height: 0; height: 100%; overflow: hidden; }
.transfer-bound { width: min(100%, 600px); margin-inline: auto; padding-inline: 20px; }
.transfer-scroll { flex: 1 1 auto; min-height: 0; overflow: auto; scrollbar-gutter: stable both-edges; }
.transfer-page h2 { margin: 0; font-size: 21px; line-height: 30px; font-weight: 600; }
.transfer-icon { flex: none; width: 22px; height: 22px; }
.transfer-caption { color: var(--muted, #566477); font-size: 12px; line-height: 19px; }
.ellipsis { overflow: hidden; white-space: nowrap; text-overflow: ellipsis; }
.transfer-text { display: grid; flex: 1 1 auto; min-width: 0; font-size: 14px; line-height: 21px; }
.transfer-text p, .transfer-text span { margin: 0; }
.task-header { flex: 0 0 124px; padding-top: 20px; }
.task-heading { display: flex; align-items: center; gap: 10px; height: 32px; }
.task-heading h2 { flex: 1 1 auto; min-width: 0; }
.task-heading > .transfer-caption { flex: none; }
.task-route { display: grid; grid-template-columns: minmax(0, 1fr) 32px minmax(0, 1fr); align-items: center; height: 48px; margin-top: 12px; }
.task-endpoint { display: flex; align-items: center; gap: 9px; min-width: 0; }
.task-endpoint > .transfer-icon, .route-chevron, .file-icon, .sender-icon { color: var(--muted, #707a88); }
.route-chevron { justify-self: center; width: 16px; height: 16px; }
.file-icon { width: 24px; height: 24px; }
.task-items { display: grid; gap: 12px; margin: 0 0 12px; padding: 0; list-style: none; }
.task-card { padding: 14px; border: 1px solid var(--line, #dce0e5); border-radius: 9px; background: var(--surface, #fff); }
.task-row { display: flex; align-items: center; gap: 12px; min-width: 0; }
.task-row > button { flex: none; }
.task-row .open-file { min-width: 76px; }
.task-folder-member { margin-inline-start: 16px; }
.transfer-page .task-button { min-height: 40px; padding: 7px 16px; border: 0; border-radius: 7px; background: var(--button-surface, #edf0f2); color: var(--foreground, #1d252f); font: inherit; font-size: 14px; font-weight: 500; }
.transfer-page .task-button:hover:not(:disabled) { background: var(--highlight, #e7eaee); }
.transfer-page .task-button.primary { background: var(--accent, #0078ff); color: var(--on-accent, #fff); }
.transfer-page .task-button.primary:hover:not(:disabled) { filter: brightness(.92); }
.task-actions { display: flex; flex-wrap: wrap; justify-content: flex-end; align-items: center; gap: 8px; }
.task-footer { flex: none; min-height: 116px; padding-top: 16px; padding-bottom: 16px; }
.task-footer-active { min-height: 128px; }
.task-totals { display: flex; justify-content: space-between; align-items: center; gap: 12px; min-height: 20px; }
.task-totals > :last-child { flex: none; }
.task-rate { display: block; text-align: end; font-size: 14px; line-height: 20px; }
.task-progress { height: 4px; overflow: hidden; margin-top: 8px; border-radius: 4px; background: var(--line, #dce0e5); }
.task-progress > span { display: block; height: 100%; border-radius: inherit; background: var(--accent, #0078ff); }
.file-progress { height: 3px; margin-top: 12px; }
.detail-actions { margin-top: 16px; }
.final-action { display: flex; justify-content: flex-end; }
.transfer-error { color: var(--danger, #a73535); font-size: 13px; line-height: 20px; overflow-wrap: anywhere; }
.transfer-error.task-card { margin: 0 0 12px; }
.file-error { margin: 8px 0 0; }
.incoming-body, .task-list { padding-top: 20px; padding-bottom: 20px; }
.incoming-sender { display: flex; align-items: center; gap: 12px; margin: 16px 0 12px; }
.incoming-sender .transfer-text > p { font-size: 16px; line-height: 24px; }
.sender-icon { width: 28px; height: 28px; }
.summary-line { font-size: 14px; }
.incoming-toggle { display: flex; justify-content: center; margin: 12px 0 18px; }
.incoming-options { display: grid; gap: 8px; margin-bottom: 12px; font-size: 14px; }
.directory-value { font-size: 13px; overflow-wrap: anywhere; }
.batch-title { margin-top: 12px; }
.batch-actions { justify-content: space-between; margin-top: 4px; }
.incoming-selection { display: flex; justify-content: space-between; align-items: center; gap: 8px; margin-bottom: 10px; }
.incoming-file { cursor: pointer; }
.incoming-file input { flex: none; width: 24px; height: 24px; accent-color: var(--accent, #0078ff); }
.incoming-field { display: grid; gap: 4px; min-width: 0; font-size: 13px; }
.incoming-field input { width: 100%; }
.file-field { margin-top: 12px; }
.option-check { display: flex; align-items: center; gap: 8px; }
.incoming-message { margin: 12px 0; white-space: pre-wrap; overflow-wrap: anywhere; }
.incoming-footer { flex: none; min-height: 88px; padding-block: 20px; }
.incoming-auto-receive { min-height: 32px; margin-bottom: 8px; font-size: 14px; }
.incoming-auto-receive input { flex: none; width: 20px; height: 20px; margin: 0; accent-color: var(--accent, #0078ff); }
.incoming-footer .task-actions { justify-content: space-between; }
.incoming-footer > p { margin: 0 0 4px; }
.task-list-title { display: flex; align-items: center; gap: 10px; margin-bottom: 25px; }
.task-list .task-items { gap: 10px; }
.task-list-card { position: relative; padding: 0; }
.transfer-page .task-list-link { display: flex; align-items: center; gap: 15px; width: 100%; padding: 15px; border: 0; border-radius: inherit; background: transparent; color: inherit; text-align: left; font: inherit; }
.transfer-page .task-list-link:hover { background: var(--highlight, #e7eaee); }
.task-peer { font-size: 18px; line-height: 24px; }
.list-icon { width: 32px; height: 32px; }
.list-chevron { width: 20px; height: 20px; }
.task-list-card:has(.task-remove) .task-list-link { padding-right: 44px; }
.transfer-page .task-remove { position: absolute; right: 8px; top: 50%; display: grid; place-items: center; width: 32px; height: 32px; transform: translateY(-50%); border: 0; padding: 0; background: transparent; color: var(--muted, #566477); opacity: 0; }
.task-list-card:hover .task-remove, .task-list-card:focus-within .task-remove { opacity: 1; }
.remove-confirm { margin-top: 8px; font-size: 13px; }
@media (max-width: 419px) { .final-action { flex-basis: 100%; } }
</style>
