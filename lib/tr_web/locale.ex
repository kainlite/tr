defmodule TrWeb.Locale do
  @moduledoc """
  The site's two languages and the link from a page to the same page in the
  other language.
  """

  @locales ["en", "es"]

  @doc "The supported locales."
  def locales, do: @locales

  @doc "Returns the locale when it is supported, otherwise English."
  def normalize(locale) when locale in @locales, do: locale
  def normalize(_locale), do: "en"

  @doc "The language a page links to from its language switch."
  def other("es"), do: "en"
  def other(_locale), do: "es"

  @doc """
  The path of the current page in `other`: the leading `/en` or `/es` segment is
  swapped, and a path without one gets it prefixed. Empty segments and
  backslashes are dropped, so the result is always a same-origin path that
  starts with `/en` or `/es`. When the result is not a page (a route that only
  exists without a locale, such as the admin dashboard), it falls back to the
  home page in that language. A non-empty `query` string is kept on a page
  link and dropped on that fallback.
  """
  def switch_path(path, other, query \\ nil) when other in @locales do
    rest =
      case String.split(path || "/", ["/", "\\"], trim: true) do
        [locale | rest] when locale in @locales -> rest
        segments -> segments
      end

    candidate = Enum.join(["", other | rest], "/")

    if page?(candidate), do: with_query(candidate, query), else: "/" <> other
  end

  defp page?(path) do
    match?(%{}, Phoenix.Router.route_info(TrWeb.Router, "GET", path, ""))
  end

  defp with_query(path, query) when is_binary(query) and query != "", do: path <> "?" <> query
  defp with_query(path, _query), do: path
end

defmodule TrWeb.RestoreLocale do
  @moduledoc """
    Restore the locale from the session, and keep the page's path in the
    `:current_path` assign and the same page in the other language in
    `:language_path`, for the shared layout's navigation and language link.
  """
  def on_mount(:default, %{"locale" => locale}, _session, socket) do
    Gettext.put_locale(TrWeb.Gettext, locale)
    {:cont, track_current_path(socket)}
  end

  # catch-all case
  def on_mount(:default, _params, _session, socket), do: {:cont, track_current_path(socket)}

  # handle_params hooks are only allowed on LiveViews mounted by the router.
  defp track_current_path(%Phoenix.LiveView.Socket{router: nil} = socket), do: socket

  defp track_current_path(socket) do
    Phoenix.LiveView.attach_hook(socket, :current_path, :handle_params, fn _params, uri, socket ->
      %URI{path: path, query: query} = URI.parse(uri)
      other = TrWeb.Locale.other(TrWeb.Locale.normalize(Gettext.get_locale(TrWeb.Gettext)))

      {:cont,
       Phoenix.Component.assign(socket,
         current_path: path,
         language_path: TrWeb.Locale.switch_path(path, other, query)
       )}
    end)
  end
end

defmodule TrWeb.Plugs.Locale do
  @moduledoc """
    Restore the locale from the session for non-liveviews, and assign the
    request path as `:current_path` and the same page in the other language as
    `:language_path`, for the shared layout's navigation and language link.
  """
  import Plug.Conn

  @locales TrWeb.Locale.locales()

  def init(default), do: default

  def call(%Plug.Conn{params: %{"locale" => loc}} = conn, _default) when loc in @locales do
    put_locale(conn, loc)
  end

  def call(conn, default), do: put_locale(conn, default)

  defp put_locale(conn, locale) do
    Gettext.put_locale(TrWeb.Gettext, locale)
    other = TrWeb.Locale.other(locale)

    conn
    |> assign(:locale, locale)
    |> assign(:current_path, conn.request_path)
    |> assign(
      :language_path,
      TrWeb.Locale.switch_path(conn.request_path, other, conn.query_string)
    )
  end
end
