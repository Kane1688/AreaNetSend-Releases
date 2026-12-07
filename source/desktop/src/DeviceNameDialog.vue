<script setup lang="ts">
import { nextTick, onUnmounted, ref } from 'vue'
import DesktopDialog from './DesktopDialog.vue'
import DesktopIcon from './DesktopIcon.vue'
import { translate } from './locale'
import { callProduct, displayDeviceName, type ProductAction, type ProductState } from './product'

const props = defineProps<{ state: ProductState; perform: ProductAction }>()
const emit = defineEmits<{ close: [] }>()
const t = (key: string, fallback = '') => translate(props.state.language, key, fallback)
const draft = ref(displayDeviceName(props.state))
const saving = ref(false)
const error = ref('')
let alive = true

onUnmounted(() => { alive = false })

async function save(shortcut?: 'random' | 'system') {
  if (saving.value) return
  saving.value = true
  error.value = ''
  const original = draft.value
  try {
    const proposed = shortcut === 'random' ? (await callProduct<{ alias: string }>('suggestDeviceAlias'))?.alias :
      shortcut === 'system' ? props.state.systemAlias : original
    if (!alive || draft.value !== original) return
    const alias = proposed?.trim() ?? ''
    if (!alias || alias.length > 80) {
      error.value = t('PcUi.invalidValue', '请输入有效的设置值。')
      return
    }
    if (shortcut) draft.value = alias
    const success = await props.perform('updateSettings', { settings: { alias } })
    await nextTick()
    if (!alive || draft.value.trim() !== alias) return
    if (!success || props.state.settings?.alias !== alias) {
      error.value = props.state.lastError || t('PcUi.invalidValue', '请输入有效的设置值。')
    } else if (!shortcut) emit('close')
  } catch (failure) {
    if (alive) error.value = failure instanceof Error ? failure.message : String(failure)
  } finally {
    if (alive) saving.value = false
  }
}
</script>

<template>
  <DesktopDialog :title="t('Settings.deviceName', '设备名称')" :close-label="t('PcUi.close', '关闭')" @close="emit('close')">
    <form class="desktop-form" @submit.prevent="save()">
      <input v-model="draft" :aria-label="t('Settings.deviceName', '设备名称')" maxlength="80" required data-autofocus @input="error = ''">
      <div class="name-shortcuts">
        <button type="button" class="icon-button" :aria-label="t('PcUi.generateRandomAlias')" :title="t('PcUi.generateRandomAlias')" :disabled="saving" @click="save('random')">
          <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" aria-hidden="true"><rect x="4" y="4" width="16" height="16" rx="3"/><path d="M8 8h.1m7.9 0h.1M12 12h.1M8 16h.1m7.9 0h.1"/></svg>
        </button>
        <button type="button" class="icon-button" :aria-label="t('PcUi.useSystemAlias')" :title="t('PcUi.useSystemAlias')" :disabled="saving || !state.systemAlias?.trim()" @click="save('system')"><DesktopIcon name="monitor" /></button>
      </div>
      <p v-if="error" class="name-error" role="alert">{{ error }}</p>
      <button type="submit" class="primary" :disabled="saving">{{ t('Library.save', '保存') }}</button>
    </form>
  </DesktopDialog>
</template>

<style scoped>
.name-shortcuts { display: flex; justify-content: flex-end; gap: 8px; }
.name-error { color: var(--danger); font-size: 12px; }
</style>
