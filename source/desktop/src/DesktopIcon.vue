<script setup lang="ts">
defineProps<{ name: string }>()
const paths: Record<string, string> = {
  send: 'M12 16V3m-5 5 5-5 5 5M5 14v7h14v-7', receive: 'M12 3v13m-5-5 5 5 5-5M5 14v7h14v-7',
  history: 'M3 12a9 9 0 1 0 2.6-6.4L3 8m0-4v4h4m5-1v5l3 2',
  settings: 'M9.5 3h5l.6 2.3 2 .9 2.1-.8 2.5 4.3-1.6 1.6v2.2l1.6 1.6-2.5 4.3-2.1-.8-2 .9-.6 2.3h-5l-.6-2.3-2-.9-2.1.8-2.5-4.3 1.6-1.6v-2.2L2.3 9.7l2.5-4.3 2.1.8 2-.9L9.5 3ZM15.5 12a3.5 3.5 0 1 1-7 0 3.5 3.5 0 0 1 7 0Z',
  file: 'M5 3h9l5 5v13H5zM14 3v5h5M8 12h8m-8 4h6', folder: 'M2.5 5h7l2 3h10v12h-19z', text: 'M4 4h16v12h-8l-5 4v-4H4zM8 8h8m-8 4h5',
  refresh: 'M20 4v5h-5m-11 11v-5h5M4.4 9a8 8 0 0 1 13-3l2.6 3M4 15l2.6 3a8 8 0 0 0 13-3',
  link: 'm9 15 6-6m-4-1 3-3a3.5 3.5 0 0 1 5 5l-3 3m-3 3-3 3a3.5 3.5 0 0 1-5-5l3-3',
  monitor: 'M2.5 3.5h19v13h-19zM12 16.5V21m-5 0h10', phone: 'M7 2.5h10v19H7zM10 18.5h4',
  close: 'm6 6 12 12M18 6 6 18', add: 'M12 4v16M4 12h16', info: 'M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0ZM12 11v6m0-10v1',
  edit: 'm4 16 12-12 4 4L8 20H4zm10-10 4 4', remove: 'M3 6h18M9 6V3h6v3m-9 0 1 15h10l1-15M10 10v7m4-7v7',
  copy: 'M9 8h11v13H9zM15 8V3H4v13h5',
  clipboard: 'M8 5H5v16h14V5h-3M8 3h8v5H8zM8 12h8m-8 4h6',
  qr: 'M3 3h6v6H3zM15 3h6v6h-6zM3 15h6v6H3zM15 15h2v2h-2zM20 14v4h-3v3M21 21h-1M12 3v8H3M12 15v6M16 12h5',
  back: 'm10 5-7 7 7 7M3 12h18', check: 'm5 12 4 4L19 6',
  chevron: 'm9 6 6 6-6 6', image: 'M3 3h18v18H3zM3 18l5-5 4 4 4-5 5 4m-6-7h.1', device: 'M5 5h14v14H5zM9 9h6m-6 5h3',
}
</script>

<template>
  <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false">
    <path :d="paths[name] || paths.monitor" />
  </svg>
</template>
