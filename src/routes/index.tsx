import { useState } from "react"
import { Link, createFileRoute } from "@tanstack/react-router"
import { Button } from "@/components/ui/button"
import { InvitationSections } from "@/components/site/invitation-sections"
import { RsvpDraftForm } from "@/components/site/rsvp-draft-form"
import { pingServer } from "@/lib/ping.functions"
import { m } from "@/paraglide/messages.js"

const App = () => {
  const [pingResult, setPingResult] = useState("")

  const onPing = async () => {
    const result = await pingServer({ data: { message: "phase1-ping" } })
    setPingResult(JSON.stringify(result))
  }

  return (
    <div className="flex flex-col gap-8">
      <InvitationSections />
      <RsvpDraftForm />
      <p>
        <Link to="/login">{m.nav_login()}</Link>
      </p>
      <p>
        <Button type="button" onClick={onPing}>
          {m.ping_label()}
        </Button>
      </p>
      {pingResult ? <p>{pingResult}</p> : null}
    </div>
  )
}

export const Route = createFileRoute("/")({
  component: App,
})
