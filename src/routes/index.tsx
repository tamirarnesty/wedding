import { useState } from "react"
import { Link, createFileRoute } from "@tanstack/react-router"
import { pingServer } from "@/lib/ping.functions"

const App = () => {
  const [pingResult, setPingResult] = useState("")

  const onPing = async () => {
    const result = await pingServer({ data: { message: "phase1-ping" } })
    setPingResult(JSON.stringify(result))
  }

  return (
    <main className="container mx-auto p-4 pt-16">
      <h1>Wedding</h1>
      <p>Invitation details coming soon.</p>
      <p>
        <Link to="/login">Log in</Link>
      </p>
      <p>
        <button
          type="button"
          className="rounded border px-3 py-1"
          onClick={onPing}
        >
          Ping server
        </button>
      </p>
      {pingResult ? <p>{pingResult}</p> : null}
    </main>
  )
}

export const Route = createFileRoute("/")({
  component: App,
})
