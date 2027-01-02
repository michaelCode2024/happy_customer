<script setup lang="ts">
defineProps<{ name: 'iOS' | 'Android' | 'macOS' | 'Windows' }>()
</script>

<template>
  <svg v-if="name === 'Windows'" viewBox="0 0 22 22" width="20" height="20" fill="#1266df" aria-hidden="true"><path d="M1 4l8-1v7H1zm9-1.2L21 1v9H10zM1 11h8v7l-8-1zm9 0h11v9l-11-1.8z"/></svg>
  <svg v-else-if="name === 'Android'" aria-hidden="true" viewBox="0 0 30 22" width="25" height="22"><path d="M1 19C2 2 28 2 29 19Z" fill="#10bc75"/><path d="m8 8-3-5M22 8l3-5" stroke="#10bc75" stroke-width="2" stroke-linecap="round"/><g fill="white"><circle cx="9" cy="14" r="1.55"/><circle cx="21" cy="14" r="1.55"/></g></svg>
  <svg v-else aria-hidden="true" viewBox="0 0 24 24" width="20" height="20"><path fill="#18172b" d="M17.1.6c.2 2.9-2.1 5.6-4.9 5.5-.3-2.6 2.1-5.2 4.9-5.5M21.5 8.4c-4 2.3-3.2 7.6.6 9-1 2.8-3.1 6-5.1 6-1.5 0-2.7-1-4.3-1s-3 1-4.4 1c-2.6 0-6.6-6-6.3-11.2.2-3.6 2.8-6.2 6-6.2 1.8 0 3.1 1.1 4.4 1.1 1.3 0 2.8-1.1 4.6-1.1 1.9 0 3.3.7 4.5 2.4Z"/></svg>
</template>
