import { createFileRoute } from "@tanstack/react-router"

const LoginStub = () => {
  return (
    <>
      <h1>Login stub</h1>
      <p className="text-pretty">
        Stub route only. The password gate arrives in a later phase.
      </p>
    </>
  )
}

export const Route = createFileRoute("/login")({
  component: LoginStub,
})
