<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref } from 'vue'
import appIcon from '../../../../assets/icons/app-icon.png?inline'
import DesktopIcon from './DesktopIcon.vue'

const props = defineProps<{ animated: boolean; label: string; platform?: string }>()
const isMac = computed(() => props.platform === 'macos')
const visible = ref(true)
const playing = computed(() => props.animated && visible.value)
const visibilityChanged = () => { visible.value = !document.hidden }
onMounted(() => {
  visibilityChanged()
  document.addEventListener('visibilitychange', visibilityChanged)
})
onUnmounted(() => document.removeEventListener('visibilitychange', visibilityChanged))
</script>

<template>
  <div class="receive-device-hero" :data-animated="playing" :data-platform="platform || 'unknown'" role="img" :aria-label="label">
    <div class="hero-orbit orbit-outer" /><div class="hero-orbit orbit-middle" /><div class="hero-orbit orbit-inner" />
    <span class="hero-packet packet-left"><DesktopIcon name="file" /></span>
    <span class="hero-packet packet-top"><DesktopIcon name="file" /></span>
    <span class="hero-packet packet-right"><DesktopIcon name="image" /></span>
    <div class="hero-computer" :data-device-form="isMac ? 'laptop' : 'monitor'">
      <div class="hero-display"><img class="receive-icon" :src="appIcon" alt="" width="76" height="76"><span class="hero-camera" /></div>
      <template v-if="isMac"><div class="hero-laptop-base"><span /></div></template>
      <template v-else><div class="hero-stand" /><div class="hero-base" /></template>
      <span class="hero-receive-badge"><DesktopIcon name="receive" /></span>
    </div>
  </div>
</template>

<style scoped>
.receive-device-hero {
  position: relative;
  inline-size: min(100%, 340px);
  aspect-ratio: 1.2;
  pointer-events: none;
  container-type: inline-size;
  --hero-blue: #3789f6;
  --hero-orange: #eba44a;
}
.hero-orbit { position: absolute; inset: 50% auto auto 50%; border: 1px solid var(--hero-orange); border-radius: 50%; transform: translate(-50%, -50%); }
.orbit-outer { inline-size: 96%; aspect-ratio: 1; opacity: .17; }
.orbit-middle { inline-size: 74%; aspect-ratio: 1; opacity: .23; }
.orbit-inner { inline-size: 52%; aspect-ratio: 1; opacity: .25; background: color-mix(in srgb, var(--orange-tint) 40%, transparent); }
.hero-computer { position: absolute; z-index: 1; inline-size: 58%; block-size: 53%; inset: 28% auto auto 21%; }
.hero-display {
  position: absolute; inset: 0 0 16%; display: grid; place-items: center;
  border: 3px solid var(--hero-blue); border-radius: 18px;
  background: color-mix(in srgb, var(--blue-tint) 43%, var(--surface-soft));
}
.receive-icon { inline-size: 32%; block-size: auto; border-radius: 20%; opacity: .62; }
.hero-camera { position: absolute; inset: 9px auto auto 50%; inline-size: 4px; block-size: 4px; border-radius: 50%; background: var(--hero-blue); opacity: .5; }
.hero-stand { position: absolute; inset: 84% auto auto 45%; inline-size: 10%; block-size: 13%; border-inline: 3px solid var(--hero-blue); background: var(--blue-tint); }
.hero-base { position: absolute; inset: auto 30% 0; block-size: 3px; border-radius: 3px; background: var(--hero-blue); }
.hero-computer[data-device-form="laptop"] { inline-size: 62%; block-size: 47%; inset: 31% auto auto 19%; }
[data-device-form="laptop"] .hero-display { inset: 0 6% 9%; border-radius: 14px 14px 5px 5px; }
.hero-laptop-base { position: absolute; inset: auto -5% 0; block-size: 10%; border: 3px solid var(--hero-blue); border-radius: 2px 2px 14px 14px; background: var(--blue-tint); }
.hero-laptop-base > span { position: absolute; inset: -3px 38% auto; block-size: 5px; border-radius: 0 0 5px 5px; background: var(--hero-blue); opacity: .55; }
[data-device-form="laptop"] .hero-receive-badge { inset-block-end: 9%; }
.hero-receive-badge {
  position: absolute; inset: auto -12px 13% auto; display: grid; place-items: center;
  inline-size: 44px; block-size: 44px; border: 4px solid var(--surface-soft); border-radius: 50%;
  background: var(--accent); color: var(--on-accent);
}
.hero-receive-badge svg { inline-size: 24px; block-size: 24px; }
.hero-packet {
  position: absolute; z-index: 2; display: grid; place-items: center; inline-size: 52px; block-size: 62px;
  border: 1.5px solid var(--hero-orange); border-radius: 12px;
  background: var(--surface); color: var(--orange);
}
.hero-packet svg { inline-size: 32px; block-size: 32px; }
.packet-left { inset: 27% auto auto 0; --travel-x: calc(50cqi - 26px); --travel-y: 13.5cqi; }
.packet-top { inset: 0 auto auto 43%; --travel-x: calc(7cqi - 26px); --travel-y: calc(45cqi - 31px); }
.packet-right { inset: 65% 0 auto auto; --travel-x: calc(26px - 50cqi); --travel-y: -18.2cqi; }
[data-animated="true"] .hero-packet { animation: receive-packet 4.2s ease-in-out infinite; }
[data-animated="true"] .packet-top { animation-delay: -1.4s; }
[data-animated="true"] .packet-right { animation-delay: -2.8s; }
@keyframes receive-packet {
  0%, 10% { transform: translate(0, 0); opacity: 1; }
  70% { transform: translate(var(--travel-x), var(--travel-y)) scale(.84); opacity: 1; }
  85%, 100% { transform: translate(var(--travel-x), var(--travel-y)) scale(.55); opacity: 0; }
}
@media (prefers-reduced-motion: reduce) { [data-animated="true"] .hero-packet { animation: none; } }
</style>
