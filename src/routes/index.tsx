import { createFileRoute } from "@tanstack/react-router"
import { InvitationSections } from "@/components/site/invitation-sections"
import { RsvpDraftForm } from "@/components/site/rsvp-draft-form"
import { Button } from "@/components/ui/button"
import { m } from "@/paraglide/messages.js"

const App = () => {
  return (
    <div className="flex flex-col gap-8">
      <InvitationSections />
      <RsvpDraftForm />
      <p>
        <Button
          type="button"
          variant="outline"
          onClick={() => {
            void fetch("/logout", { method: "POST" }).then(() => {
              window.location.assign("/login")
            })
          }}
        >
          {m.login_logout()}
        </Button>
      </p>
    </div>
  )
}

export const Route = createFileRoute("/")({
  component: App,
})
