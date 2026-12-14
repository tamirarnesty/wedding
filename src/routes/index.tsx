import { Link, createFileRoute } from "@tanstack/react-router"

const App = () => {
  return (
    <main className="container mx-auto p-4 pt-16">
      <h1>Wedding</h1>
      <p>Invitation details coming soon.</p>
      <p>
        <Link to="/login">Log in</Link>
      </p>
    </main>
  )
}

export const Route = createFileRoute("/")({
  component: App,
})
