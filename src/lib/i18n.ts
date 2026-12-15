import { getLocale, getTextDirection, setLocale } from "@/paraglide/runtime.js"
import type { Locale } from "@/paraglide/runtime.js"

const EVENT_TIMEZONE = "America/New_York"
const EVENT_INSTANT = "2027-06-12T17:00:00-04:00"

const formatEventDate = (locale: Locale) =>
  new Intl.DateTimeFormat(locale, {
    dateStyle: "full",
    timeStyle: "short",
    timeZone: EVENT_TIMEZONE,
  }).format(new Date(EVENT_INSTANT))

const switchLocale = (next: Locale) => {
  void setLocale(next)
}

export {
  EVENT_TIMEZONE,
  formatEventDate,
  getLocale,
  getTextDirection,
  switchLocale,
}
export type { Locale }
