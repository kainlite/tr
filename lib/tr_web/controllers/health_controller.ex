defmodule TrWeb.HealthController do
  @moduledoc """
  Liveness and readiness probes. They answer from the router without the
  browser pipeline, so a probe never touches the session, the database or
  Gettext and never gets a cookie.
  """
  use Phoenix.Controller, formats: []

  import Plug.Conn

  def healthz(conn, _params), do: ok(conn)

  def readyz(conn, _params), do: ok(conn)

  defp ok(conn) do
    conn
    |> put_resp_header("cache-control", "no-store")
    |> text("ok")
  end
end
