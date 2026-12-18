import { Link, createFileRoute } from "@tanstack/react-router"
import { InvitationSections } from "@/components/site/invitation-sections"
import { RsvpDraftForm } from "@/components/site/rsvp-draft-form"
import { m } from "@/paraglide/messages.js"

const App = () => {
  return (
    <div className="flex flex-col gap-8">
      <InvitationSections />
      <RsvpDraftForm />
      <p>
        <Link to="/login">{m.nav_login()}</Link>
      </p>
    </div>
  )
}

export const Route = createFileRoute("/")({
  component: App,
})
