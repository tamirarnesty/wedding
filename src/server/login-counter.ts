import { DurableObject } from "cloudflare:workers"

type LoginCounterState = {
  windowStartedAt: number
  failures: number
  lockedUntil: number | null
}

const WINDOW_MS = 15 * 60 * 1000
const LOCK_MS = 15 * 60 * 1000
const MAX_FAILURES = 5

export class LoginCounter extends DurableObject<Env> {
  async attempt(
    passwordOk: boolean
  ): Promise<{ allowed: boolean; locked: boolean }> {
    const now = Date.now()
    const state: LoginCounterState = (await this.ctx.storage.get("state")) ?? {
      windowStartedAt: now,
      failures: 0,
      lockedUntil: null,
    }

    if (state.lockedUntil !== null && now < state.lockedUntil) {
      return { allowed: false, locked: true }
    }

    if (state.lockedUntil !== null && now >= state.lockedUntil) {
      state.lockedUntil = null
      state.failures = 0
      state.windowStartedAt = now
    }

    if (now - state.windowStartedAt >= WINDOW_MS) {
      state.windowStartedAt = now
      state.failures = 0
    }

    if (passwordOk) {
      state.failures = 0
      state.lockedUntil = null
      state.windowStartedAt = now
      await this.ctx.storage.put("state", state)
      return { allowed: true, locked: false }
    }

    state.failures += 1
    if (state.failures >= MAX_FAILURES) {
      state.lockedUntil = now + LOCK_MS
    }
    await this.ctx.storage.put("state", state)
    return {
      allowed: false,
      locked: state.lockedUntil !== null,
    }
  }
}
