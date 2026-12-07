<script setup lang="ts">
import { inject, nextTick, onMounted, onUnmounted, ref, useId } from 'vue'
import DesktopIcon from './DesktopIcon.vue'
import { productFeedback } from './product'

defineProps<{ title: string; closeLabel: string; persistent?: boolean; hideFeedback?: boolean }>()
const emit = defineEmits<{ close: [] }>()
const dialog = ref<HTMLDialogElement>()
const titleId = useId()
const previousFocus = document.activeElement
const feedback = inject(productFeedback)
onMounted(async () => {
  dialog.value?.showModal()
  await nextTick()
  dialog.value?.querySelector<HTMLElement>('[data-autofocus]')?.focus()
})
onUnmounted(() => {
  if (previousFocus instanceof HTMLElement && previousFocus.isConnected) previousFocus.focus()
})
</script>

<template>
  <Teleport to=".desktop-shell">
  <dialog ref="dialog" class="desktop-dialog" :aria-labelledby="titleId" @cancel.prevent="!persistent && emit('close')" @click.self="!persistent && emit('close')">
    <div class="desktop-dialog-inner">
      <header class="desktop-dialog-title">
        <h2 :id="titleId">{{ title }}</h2>
        <button v-if="!persistent" type="button" class="icon-button" :aria-label="closeLabel" :title="closeLabel" @click="emit('close')"><DesktopIcon name="close" /></button>
      </header>
      <slot />
      <div v-if="!hideFeedback && feedback?.message.value" class="dialog-feedback" role="alert"><span>{{ feedback.message.value }}</span><button type="button" class="icon-button" :aria-label="closeLabel" @click="feedback.dismiss()"><DesktopIcon name="close" /></button></div>
    </div>
  </dialog>
  </Teleport>
</template>
