import { m } from "@/paraglide/messages.js"
import { formatEventDate, getLocale } from "@/lib/i18n"

const InvitationSections = () => {
  const date = formatEventDate(getLocale())

  return (
    <>
      <section>
        <h1>{m.hero_heading()}</h1>
        <p className="text-pretty">{m.hero_subheading()}</p>
      </section>
      <section>
        <h2>{m.countdown_heading()}</h2>
        <p className="text-pretty">{m.countdown_body({ date })}</p>
      </section>
      <section>
        <h2>{m.venue_heading()}</h2>
        <p className="text-pretty">{m.venue_body()}</p>
      </section>
      <section>
        <h2>{m.schedule_heading()}</h2>
        <p className="text-pretty">{m.schedule_body()}</p>
      </section>
      <section>
        <h2>{m.dress_heading()}</h2>
        <p className="text-pretty">{m.dress_body()}</p>
      </section>
      <section>
        <h2>{m.gifts_heading()}</h2>
        <p className="text-pretty">{m.gifts_body()}</p>
      </section>
      <section>
        <h2>{m.accommodation_heading()}</h2>
        <p className="text-pretty">{m.accommodation_body()}</p>
      </section>
      <section>
        <h2>{m.faq_heading()}</h2>
        <p className="text-pretty">{m.faq_body()}</p>
      </section>
      <section>
        <h2>{m.story_heading()}</h2>
        <p className="text-pretty">{m.story_body()}</p>
        <img
          src="/photos/story.svg"
          alt={m.story_photo_alt()}
          width={640}
          height={360}
        />
      </section>
      <section>
        <h2>{m.contact_heading()}</h2>
        <p className="text-pretty">{m.contact_body()}</p>
      </section>
    </>
  )
}

export { InvitationSections }
