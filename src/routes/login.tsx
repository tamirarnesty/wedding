import { useEffect, useId, useRef, useState } from "react"
import { createFileRoute } from "@tanstack/react-router"
import { Button } from "@/components/ui/button"
import { m } from "@/paraglide/messages.js"

const TURNSTILE_SITE_KEY = "1x00000000000000000000AA"
const TURNSTILE_SRC =
  "https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit"

type TurnstileApi = {
  render: (
    element: HTMLElement,
    options: {
      sitekey: string
      callback: (token: string) => void
      "error-callback": () => void
      "expired-callback": () => void
    }
  ) => string
  reset: (widgetId: string) => void
  remove: (widgetId: string) => void
}

const turnstileApi = () =>
  (window as unknown as { turnstile?: TurnstileApi }).turnstile

const LoginPage = () => {
  const widgetId = useId()
  const widgetRef = useRef<HTMLDivElement>(null)
  const widgetInstanceId = useRef<string | undefined>(undefined)
  const [token, setToken] = useState("")
  const [error, setError] = useState("")
  const [pending, setPending] = useState(false)

  useEffect(() => {
    const host = widgetRef.current
    if (!host) {
      return
    }

    let script: HTMLScriptElement | undefined

    const failToken = () => {
      setToken("")
      setError(m.login_error())
    }

    const render = () => {
      const api = turnstileApi()
      if (!api) {
        return
      }
      widgetInstanceId.current = api.render(host, {
        sitekey: TURNSTILE_SITE_KEY,
        callback: (value) => {
          setToken(value)
        },
        "error-callback": failToken,
        "expired-callback": failToken,
      })
    }

    const existing = document.querySelector<HTMLScriptElement>(
      `script[src="${TURNSTILE_SRC}"]`
    )
    const failScript = () => {
      setError(m.login_error())
    }

    if (turnstileApi()) {
      render()
    } else {
      script = existing ?? document.createElement("script")
      script.src = TURNSTILE_SRC
      script.async = true
      script.addEventListener("load", render)
      script.addEventListener("error", failScript)
      if (!existing) {
        document.head.appendChild(script)
      }
    }

    return () => {
      script?.removeEventListener("load", render)
      script?.removeEventListener("error", failScript)
      const api = turnstileApi()
      const instanceId = widgetInstanceId.current
      if (instanceId !== undefined && api) {
        api.remove(instanceId)
      }
      widgetInstanceId.current = undefined
    }
  }, [])

  return (
    <>
      <h1>{m.login_heading()}</h1>
      <p className="text-pretty">{m.login_body()}</p>
      <form
        className="flex max-w-md flex-col gap-3"
        action={async (formData) => {
          formData.set("cf-turnstile-response", token)
          setPending(true)
          setError("")
          try {
            const response = await fetch("/login", {
              method: "POST",
              body: formData,
            })
            if (response.status !== 200) {
              const body = (await response.json().catch(() => ({}))) as {
                locked?: boolean
              }
              setError(body.locked ? m.login_locked() : m.login_error())
              setToken("")
              const api = turnstileApi()
              const instanceId = widgetInstanceId.current
              if (instanceId !== undefined && api) {
                api.reset(instanceId)
              }
              return
            }
            window.location.assign("/")
          } catch {
            setError(m.login_error())
          } finally {
            setPending(false)
          }
        }}
      >
        <label className="flex flex-col gap-1">
          {m.login_password_label()}
          <input
            name="password"
            type="password"
            autoComplete="current-password"
            required
            className="rounded-md border border-border bg-background px-2 py-1"
          />
        </label>
        <div ref={widgetRef} id={widgetId} />
        <input type="hidden" name="cf-turnstile-response" value={token} />
        <Button type="submit" disabled={pending || !token}>
          {m.login_submit()}
        </Button>
      </form>
      {error ? <p className="text-pretty">{error}</p> : null}
    </>
  )
}

export const Route = createFileRoute("/login")({
  component: LoginPage,
})
