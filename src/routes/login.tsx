import { createFileRoute } from "@tanstack/react-router"

const LoginStub = () => {
  return (
    <main className="container mx-auto p-4 pt-16">
      <h1>Login stub</h1>
      <p>Stub route only. The password gate arrives in a later phase.</p>
    </main>
  )
}

export const Route = createFileRoute("/login")({
  component: LoginStub,
})
