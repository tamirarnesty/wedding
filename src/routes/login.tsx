import { createFileRoute } from "@tanstack/react-router"
import { m } from "@/paraglide/messages.js"

const LoginStub = () => {
  return (
    <>
      <h1>{m.login_heading()}</h1>
      <p className="text-pretty">{m.login_body()}</p>
    </>
  )
}

export const Route = createFileRoute("/login")({
  component: LoginStub,
})
