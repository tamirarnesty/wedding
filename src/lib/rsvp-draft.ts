const householdId = "preview"
const storageKey = `rsvp-draft:${householdId}`

type RsvpDraft = {
  name: string
  note: string
}

const emptyDraft = (): RsvpDraft => ({ name: "", note: "" })

const isDraft = (value: unknown): value is RsvpDraft =>
  typeof value === "object" &&
  value !== null &&
  "name" in value &&
  "note" in value &&
  typeof value.name === "string" &&
  typeof value.note === "string"

const readDraft = (): RsvpDraft | null => {
  const raw = sessionStorage.getItem(storageKey)
  if (!raw) return null
  let parsed: unknown
  try {
    parsed = JSON.parse(raw)
  } catch (error) {
    if (!(error instanceof SyntaxError)) throw error
    sessionStorage.removeItem(storageKey)
    return null
  }
  if (!isDraft(parsed)) {
    sessionStorage.removeItem(storageKey)
    return null
  }
  return parsed
}

const writeDraft = (draft: RsvpDraft) => {
  sessionStorage.setItem(storageKey, JSON.stringify(draft))
}

const clearDraft = () => {
  sessionStorage.removeItem(storageKey)
}

export { clearDraft, emptyDraft, householdId, readDraft, writeDraft }
export type { RsvpDraft }
