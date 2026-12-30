<script lang="ts">
  let { d, t = 24 }: { d: string; t?: number } = $props();
</script>

<svg viewBox="0 0 24 24" width={t} height={t} aria-hidden="true"><path {d} fill="currentColor" /></svg>
