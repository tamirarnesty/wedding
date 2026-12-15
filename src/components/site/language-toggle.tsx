import { Button } from "@/components/ui/button"
import { m } from "@/paraglide/messages.js"
import { getLocale, switchLocale } from "@/lib/i18n"

const LanguageToggle = () => {
  const locale = getLocale()

  return (
    <div className="flex flex-wrap items-center gap-2">
      <span>{m.nav_language()}</span>
      <Button
        type="button"
        variant={locale === "en" ? "default" : "outline"}
        size="sm"
        aria-pressed={locale === "en"}
        onClick={() => switchLocale("en")}
      >
        {m.nav_english()}
      </Button>
      <Button
        type="button"
        variant={locale === "he" ? "default" : "outline"}
        size="sm"
        aria-pressed={locale === "he"}
        onClick={() => switchLocale("he")}
      >
        {m.nav_hebrew()}
      </Button>
    </div>
  )
}

export { LanguageToggle }
