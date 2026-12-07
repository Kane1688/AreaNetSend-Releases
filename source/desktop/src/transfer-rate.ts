import { onMounted, onUnmounted, shallowRef, watch, type Ref } from 'vue'
import { translate } from './locale'
import { formatSize, transferActive, type Transfer } from './product'

type Sample = { time: number; bytes: number }

const windowMilliseconds = 3000

export class RecentTransferRate {
  private samples: Sample[] = []

  sample(time: number, bytes: number) {
    const previous = this.samples[this.samples.length - 1]
    if (previous && (time <= previous.time || bytes < previous.bytes)) this.samples = []
    this.samples.push({ time, bytes })
    while (this.samples[0].time < time - windowMilliseconds) this.samples.shift()
    const first = this.samples[0]
    const elapsed = time - first.time
    return elapsed ? Math.round((bytes - first.bytes) * 1000 / elapsed) : 0
  }
}

export type TransferRates = ReadonlyMap<string, number>

export function hasTransferRate(task: Transfer) {
  return transferActive(task) && (task.status === 'sending' || task.status === 'receiving')
}

export function formatTransferRate(bytesPerSecond: number, language?: string) {
  return translate(language, 'Transfer.speed', '速度 {speed}/s', { speed: formatSize(bytesPerSecond) })
}

type Meter = Sample & { sampler: RecentTransferRate; rate: number }

export class ActiveTransferRates {
  private meters = new Map<string, Meter>()

  sample(tasks: Transfer[], time: number): TransferRates {
    const rates = new Map<string, number>()
    for (const task of tasks) {
      if (!hasTransferRate(task)) continue
      const bytes = task.transferredBytes ?? task.files.reduce((total, entry) =>
        total + (entry.status === 'skipped' ? 0 : Math.min(entry.bytes, entry.file.size)), 0)
      const meter = this.meters.get(task.id)
      if (!meter) {
        const sampler = new RecentTransferRate()
        this.meters.set(task.id, { sampler, bytes, time, rate: sampler.sample(time, bytes) })
        rates.set(task.id, 0)
        continue
      }
      const interval = bytes === meter.bytes ? 500 : 250
      if (bytes < meter.bytes || time - meter.time >= interval) {
        meter.rate = meter.sampler.sample(time, bytes)
        meter.bytes = bytes
        meter.time = time
      }
      rates.set(task.id, meter.rate)
    }
    for (const id of this.meters.keys()) if (!rates.has(id)) this.meters.delete(id)
    return rates
  }
}

export function useTransferRates(tasks: Readonly<Ref<Transfer[]>>) {
  const rates = shallowRef<TransferRates>(new Map())
  const meter = new ActiveTransferRates()
  let timer: number | undefined

  function stop() {
    window.clearInterval(timer)
    timer = undefined
  }

  function sample() {
    const next = meter.sample(tasks.value, performance.now())
    if (next.size !== rates.value.size || [...next].some(([id, rate]) => rates.value.get(id) !== rate)) rates.value = next
    if (!next.size) stop()
    else if (timer === undefined) timer = window.setInterval(sample, 500)
  }

  onMounted(() => { watch(tasks, sample, { immediate: true }) })
  onUnmounted(stop)
  return rates
}
