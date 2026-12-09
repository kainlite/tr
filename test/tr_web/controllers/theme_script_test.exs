defmodule TrWeb.ThemeScriptTest do
  @moduledoc """
  The theme class is set by a small script that blocks rendering in `<head>`, ahead of the
  stylesheet, so a Night visitor's first frame is already Night. It is a file from this origin:
  the CSP allows no inline script and must not be loosened for it.
  """
  use TrWeb.ConnCase, async: true

  alias TrWeb.Plugs.CSP

  @pages [
    {"/en", 200},
    {"/es/blog", 200},
    {"/en/about", 200},
    {"/en/labs", 200},
    {"/no-such-page", 404}
  ]

  defp head_of(conn, path, status) do
    conn
    |> get(path)
    |> html_response(status)
    |> Floki.parse_document!()
    |> Floki.find("head")
  end

  # The head's children in order, each as {tag, attributes, inline text}.
  defp head_children([{"head", _attrs, children}]) do
    for {tag, attrs, kids} <- children, do: {tag, Map.new(attrs), Floki.raw_html(kids)}
  end

  for {path, status} <- @pages do
    test "#{path} loads the theme script render-blocking, before the stylesheet", %{conn: conn} do
      children = conn |> head_of(unquote(path), unquote(status)) |> head_children()

      theme_at =
        Enum.find_index(children, fn {tag, attrs, _} ->
          tag == "script" and String.starts_with?(attrs["src"] || "", "/assets/theme.js")
        end)

      stylesheet_at =
        Enum.find_index(children, fn {tag, attrs, _} ->
          tag == "link" and attrs["rel"] == "stylesheet"
        end)

      assert theme_at, "#{unquote(path)} has no theme script"
      assert stylesheet_at
      assert theme_at < stylesheet_at, "the theme script comes after the stylesheet"

      {"script", attrs, inline} = Enum.at(children, theme_at)

      refute Map.has_key?(attrs, "defer")
      refute Map.has_key?(attrs, "async")
      refute attrs["type"] == "module"
      assert String.trim(inline) == ""

      # The main bundle is still deferred.
      assert Enum.any?(children, fn {tag, attrs, _} ->
               tag == "script" and String.starts_with?(attrs["src"] || "", "/assets/app.js") and
                 Map.has_key?(attrs, "defer")
             end)
    end
  end

  test "no executable inline script was added to any layout head", %{conn: conn} do
    for {path, status} <- @pages do
      for {"script", attrs, inline} <- conn |> head_of(path, status) |> head_children() do
        assert attrs["src"] || attrs["type"] in ["application/json", "application/ld+json"],
               "#{path} has an inline script: #{inspect(inline)}"
      end
    end
  end

  test "the CSP is unchanged: no inline, hash or nonce source was added for it", %{conn: conn} do
    [header] = conn |> get("/en") |> get_resp_header("content-security-policy")

    assert header == CSP.header()

    [script_src] =
      header |> String.split("; ") |> Enum.filter(&String.starts_with?(&1, "script-src "))

    assert script_src ==
             "script-src 'self' 'wasm-unsafe-eval' blob: https://cdn.jsdelivr.net https://static.cloudflareinsights.com"
  end

  test "the script is served from this origin and only sets the theme classes", %{conn: conn} do
    conn = get(conn, "/assets/theme.js")
    body = response(conn, 200)

    assert body =~ "(prefers-color-scheme: dark)"
    assert body =~ "localStorage.theme"
    assert body =~ ~s("dark")
    assert body =~ ~s("cc--darkmode")
    refute body =~ "addEventListener"
    refute body =~ "fetch("
  end

  test "it is built, watched and digested with the main bundle" do
    args = Application.fetch_env!(:esbuild, :default)[:args]

    assert "js/app.js" in args
    assert "js/theme.js" in args
    assert "--outdir=../priv/static/assets" in args
    assert "assets" in TrWeb.static_paths()
  end

  test "the toggle in app.js still sets the theme after load" do
    app = File.read!("assets/js/app.js")

    assert app =~ "function initDarkMode()"
    assert app =~ ~s|window.addEventListener("toogle-darkmode"|
    assert app =~ ~r/\ninitDarkMode\(\);\n/
  end
end
