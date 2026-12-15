import {
  HeadContent,
  Outlet,
  Scripts,
  createRootRoute,
} from "@tanstack/react-router"
import appCss from "../styles.css?url"
import { m } from "@/paraglide/messages.js"
import { getLocale, getTextDirection } from "@/lib/i18n"
import { LanguageToggle } from "@/components/site/language-toggle"

const RootDocument = ({ children }: { children: React.ReactNode }) => {
  const locale = getLocale()

  return (
    <html lang={locale} dir={getTextDirection(locale)}>
      <head>
        <HeadContent />
      </head>
      <body>
        {children}
        <Scripts />
      </body>
    </html>
  )
}

const RootComponent = () => {
  return (
    <main className="mx-auto max-w-2xl p-4 pt-16">
      <LanguageToggle />
      <Outlet />
    </main>
  )
}

export const Route = createRootRoute({
  component: RootComponent,
  head: () => ({
    meta: [
      {
        charSet: "utf-8",
      },
      {
        name: "viewport",
        content: "width=device-width, initial-scale=1",
      },
      {
        name: "robots",
        content: "noindex, nofollow",
      },
      {
        title: m.site_title(),
      },
    ],
    links: [
      {
        rel: "stylesheet",
        href: appCss,
      },
    ],
  }),
  notFoundComponent: () => (
    <>
      <h1>{m.not_found_heading()}</h1>
      <p className="text-pretty">{m.not_found_body()}</p>
    </>
  ),
  shellComponent: RootDocument,
})
