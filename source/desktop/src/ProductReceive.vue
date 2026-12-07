<script setup lang="ts">
import { computed, inject, ref } from 'vue'
import DesktopIcon from './DesktopIcon.vue'
import DeviceNameDialog from './DeviceNameDialog.vue'
import FirewallAccessDialog from './FirewallAccessDialog.vue'
import ReceiveDeviceHero from './ReceiveDeviceHero.vue'
import ReceiveQrPanel from './ReceiveQrPanel.vue'
import { translate } from './locale'
import { displayDeviceName, productFeedback, productStatus, useAutomaticReceive, type ProductAction, type ProductState } from './product'

const props = defineProps<{ state: ProductState; perform: ProductAction }>()
const emit = defineEmits<{ 'open-send': [] }>()
const network = ref<HTMLDialogElement>()
const editingName = ref(false)
const enablingLan = ref(false)
const { saving: savingQuickSave, update: setAutomaticReceive } = useAutomaticReceive(() => props.state.settings?.quickSave, props.perform)
const feedback = inject(productFeedback)
const t = (key: string, fallback = '', values?: Record<string, string | number>) => translate(props.state.language, key, fallback, values)

const alias = computed(() => displayDeviceName(props.state))
const firewallSetupRequired = computed(() => props.state.desktop?.firewallSetupRequired === true)
const receivingPaused = computed(() => firewallSetupRequired.value || props.state.desktop?.privateLanUnavailable === true)
const canReceive = computed(() => !receivingPaused.value && !!props.state.ready && props.state.receivingEnabled !== false)
const receiveHint = computed(() => t(firewallSetupRequired.value ? 'DesktopMessages.firewallSetupHint' : 'DesktopMessages.privateLanReceiveHint'))
const status = computed(() => receivingPaused.value || (props.state.ready && props.state.receivingEnabled !== false)
  ? productStatus(props.state) || t('Status.readyToReceive', '可接收文件')
  : t('PcReceive.offline', '离线'))
const discoveredCount = computed(() => (props.state.peers ?? []).filter(peer => peer.online).length)
const addresses = computed(() => receivingPaused.value ? [] : props.state.localIps ?? [])
const networkSummary = computed(() => [...addresses.value, props.state.settings?.port].filter(Boolean).join('\n'))
const aliasWidth = computed(() => {
  const units = Array.from(alias.value).reduce((total, character) => {
    if (/\p{Mark}/u.test(character)) return total
    if (/\s/u.test(character)) return total + 0.33
    if ('MW@#%'.includes(character)) return total + 0.9
    if ("ilI.,:;!|'".includes(character)) return total + 0.3
    return total + (character.codePointAt(0)! < 128 ? 0.58 : 1)
  }, 0)
  return Math.max(1, units * 1.18)
})
</script>

<template>
  <section class="receive-screen" aria-labelledby="receive-title">
    <h2 id="receive-title" class="receive-sr">{{ t('Common.receive', '接收') }}</h2>
    <div class="receive-toolbar">
      <span class="receive-status" :data-ready="canReceive" role="status"><span />{{ canReceive ? t('Navigation.ready') : status }}</span>
      <button type="button" class="receive-icon-button receive-info" :title="t('PcReceive.networkInformation', '设备与网络信息')"
        :aria-label="t('PcReceive.networkInformation', '设备与网络信息')" @click="network?.showModal()">
        <svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="9" /><path d="M12 11v5m0-8h.01" /></svg>
      </button>
    </div>

    <div class="receive-layout">
    <div class="receive-identity" :style="{ '--alias-width': aliasWidth }">
      <ReceiveDeviceHero :platform="state.platform" :animated="canReceive && state.settings?.animations !== false" :label="t('Receive.waitingForFiles')" />
      <button type="button" class="receive-alias" :title="alias" aria-haspopup="dialog"
        :aria-label="`${t('PcUi.rename', '重命名')} ${alias}`" :disabled="!state.settings" @click="editingName = true">
        <span class="receive-alias-text">{{ alias }}</span><DesktopIcon class="receive-alias-edit" name="edit" />
      </button>
      <p class="receive-name-hint">{{ t('Receive.deviceSelectionHint') }}</p>
      <div class="receive-automatic">
        <label><input type="checkbox" :checked="state.settings?.quickSave" :disabled="!state.settings || savingQuickSave" @change="setAutomaticReceive"><span>{{ t('Settings.quickSaveAcceptAllDevices') }}</span></label>
        <p>{{ t('Receive.automaticReceiveHint') }}</p>
      </div>
      <div v-if="receivingPaused" class="receive-lan-notice" role="status">
        <strong>{{ status }}</strong>
        <p>{{ receiveHint }}</p>
        <p v-if="firewallSetupRequired && state.desktop?.privateLanUnavailable">{{ t('DesktopMessages.privateLanReceiveHint') }}</p>
        <button v-if="firewallSetupRequired && state.desktopCapabilities?.firewallRepair" type="button" class="primary receive-enable-lan"
          :disabled="state.desktopCapabilities.working" @click="enablingLan = true">{{ t('DesktopMessages.enableLanReceiving') }}</button>
      </div>
      <div v-if="discoveredCount" class="receive-discovery">
        <p role="status">{{ t(discoveredCount === 1 ? 'Status.peersOne' : 'Status.peersMany', '已发现 {count} 台设备', { count: discoveredCount }) }}</p>
        <button type="button" class="receive-send-link" @click="emit('open-send')">{{ t('Common.send', '去发送文件') }}</button>
      </div>
    </div>
    <ReceiveQrPanel :state="state" :perform="perform" :available="canReceive" />
    <p class="receive-network-hint">{{ t('Receive.sameNetworkHint') }}</p>
    </div>

    <DeviceNameDialog v-if="editingName" :state="state" :perform="perform" @close="editingName = false" />
    <FirewallAccessDialog v-if="enablingLan" :language="state.language" :perform="perform" :working="state.desktopCapabilities?.working" @close="enablingLan = false" />

    <dialog ref="network" class="receive-dialog" aria-labelledby="network-title" @keydown.esc.stop>
      <header class="receive-dialog-header">
        <h2 id="network-title">{{ t('PcUi.network', '网络信息') }}</h2>
        <button type="button" class="receive-icon-button" :aria-label="t('PcUi.close', '关闭')" autofocus @click="network?.close()">
          <svg viewBox="0 0 24 24" aria-hidden="true"><path d="m6 6 12 12M18 6 6 18" /></svg>
        </button>
      </header>
      <p class="receive-network-muted">{{ receivingPaused ? receiveHint : t('PcUi.networkHint', '这些地址用于手动连接和排查网络问题。通常只需在另一台设备上选择设备名称。') }}</p>
      <div class="receive-network-device">
        <strong>{{ alias }}</strong>
        <p v-if="state.settings" class="receive-network-muted">{{ state.settings.tls ? 'HTTPS' : 'HTTP' }} · {{ state.settings.port }}</p>
        <p>{{ status }}</p>
      </div>
      <p v-if="!receivingPaused && !addresses.length" class="receive-network-muted">{{ t('PcUi.noNetwork', '当前没有可用的网络地址，请连接同一个 Wi-Fi 或热点。') }}</p>
      <ul v-if="addresses.length" class="receive-addresses">
        <li v-for="ip in addresses" :key="ip"><button type="button" @click="perform('copy', { text: ip })">{{ ip }}</button></li>
      </ul>
      <button v-if="!receivingPaused" class="receive-dialog-action" type="button" :disabled="!networkSummary" @click="perform('copy', { text: networkSummary })">
        {{ t('PcUi.copyAddresses', '复制网络信息') }}
      </button>
      <div v-if="feedback?.message.value" class="dialog-feedback" role="alert">
        <span>{{ feedback.message.value }}</span>
        <button type="button" class="icon-button" :aria-label="t('PcUi.close', '关闭')" @click="feedback.dismiss()"><DesktopIcon name="close" /></button>
      </div>
    </dialog>
  </section>
</template>

<style scoped>
.receive-screen {
  position: relative;
  display: grid;
  place-items: center;
  min-block-size: 100dvh;
  padding: 86px 44px 70px;
  color: var(--foreground, #20252b);
  container-type: inline-size;
}
.receive-sr {
  position: absolute;
  inline-size: 1px;
  block-size: 1px;
  overflow: hidden;
  clip-path: inset(50%);
  white-space: nowrap;
}
.receive-toolbar {
  position: absolute;
  inset-block-start: 20px;
  inset-inline-end: 20px;
  display: flex;
  align-items: center;
  gap: 10px;
}
.receive-status { display: inline-flex; align-items: center; gap: 8px; padding: 8px 14px; border-radius: 24px; color: var(--muted); background: var(--surface); font-size: 13px; }
.receive-status > span { inline-size: 7px; block-size: 7px; border-radius: 50%; background: var(--muted); }
.receive-status[data-ready="true"] > span { background: var(--success); }
.receive-layout { display: grid; grid-template-columns: minmax(0, 1fr) clamp(240px, 34cqi, 320px); align-items: center; column-gap: clamp(28px, 5cqi, 72px); row-gap: 38px; inline-size: min(100%, 900px); }
.receive-network-hint { grid-column: 1 / -1; margin: 0; text-align: center; color: var(--muted); font-size: 13px; }
button.receive-icon-button {
  display: grid;
  place-items: center;
  inline-size: 40px;
  block-size: 40px;
  padding: 0;
  border: 0;
  border-radius: 8px;
  color: var(--muted, #697480);
  background: transparent;
}
button.receive-icon-button:hover { background: var(--highlight, #e7ebef); }
button.receive-info { color: var(--accent, #007bff); }
.receive-icon-button svg {
  inline-size: 22px;
  block-size: 22px;
  fill: none;
  stroke: currentColor;
  stroke-width: 1.75;
  stroke-linecap: round;
  stroke-linejoin: round;
}
.receive-identity {
  display: grid;
  justify-items: center;
  inline-size: 100%;
  min-inline-size: 0;
  text-align: center;
  container-type: inline-size;
}
button.receive-alias {
  display: inline-flex;
  align-items: center;
  gap: 12px;
  max-inline-size: 100%;
  min-inline-size: 0;
  margin: 12px 0 0;
  padding: 0;
  border: 0;
  color: inherit;
  background: transparent;
  font-size: clamp(20px, calc((100cqi - 48px) / var(--alias-width)), 36px);
  font-weight: 650;
  line-height: 1.45;
  text-decoration: none;
}
.receive-alias-text { min-inline-size: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
button.receive-alias .receive-alias-edit { flex: none; inline-size: 30px; block-size: 30px; color: var(--muted, #697480); }
button.receive-alias:hover:not(:disabled) .receive-alias-edit { color: var(--accent, #007bff); }
.receive-name-hint { margin: 4px 0 0; color: var(--muted); font-size: 13px; }
.receive-automatic { margin-block-start: 26px; }
.receive-automatic label { display: inline-flex; align-items: center; gap: 10px; min-block-size: 36px; font-size: 17px; }
.receive-automatic input { inline-size: 21px; block-size: 21px; margin: 0; }
.receive-automatic p { margin: 5px 0 0; color: var(--muted); font-size: 12px; }
.receive-lan-notice {
  box-sizing: border-box;
  inline-size: min(100%, 380px);
  margin-block: 8px;
  padding: 12px 16px;
  border-radius: 12px;
  background: var(--highlight, #e7ebef);
}
.receive-lan-notice p { margin: 4px 0 0; color: var(--muted, #65707c); line-height: 1.5; }
.receive-enable-lan { margin-block-start: 12px; min-block-size: 40px; padding-inline: 16px; }
.receive-discovery { display: grid; justify-items: center; gap: 4px; margin-block-start: 8px; }
.receive-discovery p { margin: 0; color: var(--muted, #65707c); }
button.receive-send-link {
  padding: 5px 10px;
  border: 0;
  border-radius: 8px;
  color: var(--accent, #007bff);
  background: transparent;
}
button.receive-send-link:hover { background: var(--highlight, #e7ebef); }
.receive-dialog {
  box-sizing: border-box;
  inline-size: min(560px, calc(100vw - 60px));
  min-block-size: min(580px, calc(100dvh - 60px));
  max-block-size: calc(100dvh - 60px);
  padding: 24px;
  overflow: auto;
  border: 0;
  border-radius: 24px;
  color: var(--foreground, #20252b);
  background: var(--surface-soft, #f4f5f7);
}
.receive-dialog::backdrop { background: rgb(0 0 0 / 45%); }
.receive-dialog-header { display: flex; align-items: center; justify-content: space-between; gap: 8px; margin-block-end: 14px; }
.receive-dialog-header h2 { margin: 0; font-size: 21px; }
.receive-network-muted { color: var(--muted, #65707c); }
.receive-network-device { margin-block: 14px; }
.receive-network-device strong { font-size: 20px; }
.receive-network-device p { margin-block: 4px; }
.receive-addresses { display: grid; gap: 4px; padding: 0; margin: 0 0 10px; list-style: none; }
.receive-addresses button { inline-size: 100%; min-block-size: 36px; text-align: start; white-space: normal; overflow-wrap: anywhere; }
button.receive-dialog-action { inline-size: 100%; min-block-size: 40px; white-space: normal; }
@container (max-width: 540px) {
  .receive-layout { grid-template-columns: minmax(0, 1fr); inline-size: min(100%, 440px); row-gap: 32px; }
  .receive-identity { max-inline-size: 440px; }
  .receive-network-hint { grid-column: 1; }
}
@media (max-width: 620px) { .receive-screen { padding-inline: 20px; } }
</style>
