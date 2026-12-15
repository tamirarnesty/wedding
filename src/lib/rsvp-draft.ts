const storageKey = "rsvp-draft:preview"

type RsvpDraft = {
  name: string
  note: string
}

const emptyDraft = (): RsvpDraft => ({ name: "", note: "" })

const readDraft = (): RsvpDraft | null => {
  const raw = sessionStorage.getItem(storageKey)
  if (!raw) {
    return null
  }
  try {
    const parsed = JSON.parse(raw) as { name?: unknown; note?: unknown }
    if (typeof parsed.name === "string" && typeof parsed.note === "string") {
      return { name: parsed.name, note: parsed.note }
    }
  } catch {
    sessionStorage.removeItem(storageKey)
    return null
  }
  sessionStorage.removeItem(storageKey)
  return null
}

const writeDraft = (draft: RsvpDraft) => {
  sessionStorage.setItem(storageKey, JSON.stringify(draft))
}

const clearDraft = () => {
  sessionStorage.removeItem(storageKey)
}

export { clearDraft, emptyDraft, readDraft, writeDraft }
export type { RsvpDraft }
