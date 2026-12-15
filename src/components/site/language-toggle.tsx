import { Button } from "@/components/ui/button"
import { m } from "@/paraglide/messages.js"
import { getLocale, setLocale } from "@/paraglide/runtime.js"
import type { Locale } from "@/paraglide/runtime.js"

const LanguageToggle = () => {
  const locale = getLocale()
  const options: { value: Locale; label: string }[] = [
    { value: "en", label: m.nav_english() },
    { value: "he", label: m.nav_hebrew() },
  ]

  return (
    <div className="flex flex-wrap items-center gap-2">
      <span>{m.nav_language()}</span>
      {options.map((option) => (
        <Button
          key={option.value}
          type="button"
          variant={locale === option.value ? "default" : "outline"}
          size="sm"
          aria-pressed={locale === option.value}
          onClick={() => {
            void setLocale(option.value)
          }}
        >
          {option.label}
        </Button>
      ))}
    </div>
  )
}

export { LanguageToggle }
