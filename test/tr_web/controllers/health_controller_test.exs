defmodule TrWeb.HealthControllerTest do
  use TrWeb.ConnCase, async: false

  @probes ~w(/healthz /readyz)

  defp repo_queries(fun) do
    handler = "health-test-#{System.unique_integer([:positive])}"
    parent = self()

    :telemetry.attach(
      handler,
      [:tr, :repo, :query],
      fn _event, _measurements, metadata, _ -> send(parent, {:repo_query, metadata.source}) end,
      nil
    )

    try do
      fun.()
    after
      :telemetry.detach(handler)
    end
  end

  describe "the probes" do
    for path <- @probes do
      test "GET #{path} answers 200 ok in plain text", %{conn: conn} do
        conn = get(conn, unquote(path))

        assert conn.status == 200
        assert conn.resp_body == "ok"
        assert [content_type] = get_resp_header(conn, "content-type")
        assert content_type =~ "text/plain"
      end

      test "GET #{path} skips the browser pipeline", %{conn: conn} do
        Gettext.put_locale(TrWeb.Gettext, "es")

        conn = repo_queries(fn -> get(conn, unquote(path)) end)

        assert get_resp_header(conn, "set-cookie") == []
        assert conn.resp_cookies == %{}
        # :put_secure_browser_headers and the CSP plug both live in :browser only.
        assert get_resp_header(conn, "x-permitted-cross-domain-policies") == []
        assert get_resp_header(conn, "content-security-policy") == []
        refute Map.has_key?(conn.private, :phoenix_root_layout)
        refute Map.has_key?(conn.assigns, :current_user)
        refute Map.has_key?(conn.assigns, :locale)
        # The browser pipeline's locale plug would have reset the process locale to "en".
        assert Gettext.get_locale(TrWeb.Gettext) == "es"
        refute_received {:repo_query, _}
      end
    end

    test "a page in the browser pipeline does set the session cookie, so the check above bites",
         %{conn: conn} do
      conn = get(conn, "/en")

      assert conn.status == 200
      assert get_resp_header(conn, "x-permitted-cross-domain-policies") != []
      assert Map.has_key?(conn.resp_cookies, "_tr_key")
    end
  end

  describe "the routes around them" do
    test "an unknown single segment is still a 404", %{conn: conn} do
      assert conn |> get("/no-such-page") |> html_response(404)
    end

    test "the home pages are still served", %{conn: conn} do
      for path <- ~w(/ /en /es) do
        assert conn |> get(path) |> html_response(200) =~ "lumen-hero", "#{path} is not the home"
      end
    end

    test "the probes are not language pages" do
      assert %{plug: TrWeb.HealthController, plug_opts: :healthz} =
               Phoenix.Router.route_info(TrWeb.Router, "GET", "/healthz", "")

      assert %{plug: TrWeb.HealthController, plug_opts: :readyz} =
               Phoenix.Router.route_info(TrWeb.Router, "GET", "/readyz", "")
    end
  end
end
