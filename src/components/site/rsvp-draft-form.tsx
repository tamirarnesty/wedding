import { useEffect, useState } from "react"
import { Button } from "@/components/ui/button"
import { m } from "@/paraglide/messages.js"
import {
  clearDraft,
  emptyDraft,
  readDraft,
  writeDraft,
  type RsvpDraft,
} from "@/lib/rsvp-draft"

const RsvpDraftForm = () => {
  const [draft, setDraft] = useState<RsvpDraft>(emptyDraft)
  const [status, setStatus] = useState("")

  useEffect(() => {
    const stored = readDraft()
    if (!stored.available) {
      setStatus(m.rsvp_unavailable())
      return
    }
    if (!stored.draft) {
      return
    }
    setDraft(stored.draft)
    setStatus(m.rsvp_restored())
  }, [])

  const persist = (next: RsvpDraft) => {
    setDraft(next)
    if (!writeDraft(next)) {
      setStatus(m.rsvp_unavailable())
    }
  }

  return (
    <section>
      <h2>{m.rsvp_heading()}</h2>
      <p className="text-pretty">{m.rsvp_intro()}</p>
      <form
        className="flex max-w-md flex-col gap-3"
        onSubmit={(event) => {
          event.preventDefault()
          clearDraft()
          setDraft(emptyDraft())
          setStatus(m.rsvp_cleared())
        }}
      >
        <label className="flex flex-col gap-1">
          {m.rsvp_name_label()}
          <input
            name="name"
            value={draft.name}
            onChange={(event) =>
              persist({ ...draft, name: event.target.value })
            }
            className="rounded-md border border-border bg-background px-2 py-1"
          />
        </label>
        <label className="flex flex-col gap-1">
          {m.rsvp_note_label()}
          <textarea
            name="note"
            value={draft.note}
            onChange={(event) =>
              persist({ ...draft, note: event.target.value })
            }
            className="rounded-md border border-border bg-background px-2 py-1"
            rows={3}
          />
        </label>
        <div className="flex flex-wrap gap-2">
          <Button type="submit">{m.rsvp_submit()}</Button>
        </div>
      </form>
      {status ? <p className="text-pretty">{status}</p> : null}
    </section>
  )
}

export { RsvpDraftForm }
