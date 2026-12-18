const storageKey = "rsvp-draft:preview"

type RsvpDraft = {
  name: string
  note: string
}

const emptyDraft = () => ({ name: "", note: "" })

const withStorage = <T>(fn: () => T) => {
  try {
    return { available: true as const, value: fn() }
  } catch (error) {
    if (!(error instanceof DOMException)) throw error
    return { available: false as const }
  }
}

const readDraft = () => {
  const stored = withStorage(() => sessionStorage.getItem(storageKey))
  if (!stored.available) {
    return { available: false }
  }
  const raw = stored.value
  if (!raw) {
    return { available: true, draft: null }
  }
  try {
    const parsed = JSON.parse(raw) as { name?: unknown; note?: unknown }
    if (typeof parsed.name === "string" && typeof parsed.note === "string") {
      return {
        available: true,
        draft: { name: parsed.name, note: parsed.note },
      }
    }
  } catch {
    withStorage(() => sessionStorage.removeItem(storageKey))
    return { available: true, draft: null }
  }
  withStorage(() => sessionStorage.removeItem(storageKey))
  return { available: true, draft: null }
}

const writeDraft = (draft: RsvpDraft) =>
  withStorage(() => {
    sessionStorage.setItem(storageKey, JSON.stringify(draft))
  }).available

const clearDraft = () =>
  withStorage(() => {
    sessionStorage.removeItem(storageKey)
  }).available

export { clearDraft, emptyDraft, readDraft, writeDraft }
export type { RsvpDraft }
