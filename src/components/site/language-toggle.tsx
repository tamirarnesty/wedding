import { Button } from "@/components/ui/button"
import { m } from "@/paraglide/messages.js"
import { getLocale, locales, setLocale } from "@/paraglide/runtime.js"
import type { Locale } from "@/paraglide/runtime.js"

const labels: Record<Locale, string> = {
  en: m.nav_english(),
  he: m.nav_hebrew(),
}

const LanguageToggle = () => {
  const locale = getLocale()

  return (
    <div className="flex flex-wrap items-center gap-2">
      <span>{m.nav_language()}</span>
      {locales.map((value) => (
        <Button
          key={value}
          type="button"
          variant={locale === value ? "default" : "outline"}
          size="sm"
          aria-pressed={locale === value}
          onClick={() => {
            void setLocale(value)
          }}
        >
          {labels[value]}
        </Button>
      ))}
    </div>
  )
}

export { LanguageToggle }
