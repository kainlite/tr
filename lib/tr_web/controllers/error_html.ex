defmodule TrWeb.ErrorHTML do
  use TrWeb, :html

  # The root layout and the bodies of the 404 and 500 pages live in error_html/.
  embed_templates "error_html/*", suffix: "_template"

  @locales TrWeb.Locale.locales()

  # An unmatched route is rejected before any pipeline runs, so no locale plug
  # has set the language: the body and the layout each take it from the path.
  # They render to iodata inside Gettext.with_locale/3, so the language is set
  # only while they render and the process keeps the locale it had.
  for {status, body} <- [{"404", :not_found_template}, {"500", :server_error_template}] do
    def unquote(String.to_atom(status))(assigns),
      do: in_path_locale(assigns, fn assigns -> unquote(body)(assigns) end)
  end

  @doc "The error pages' root layout, rendered in the language of the request path."
  def root(assigns) do
    in_path_locale(assigns, fn assigns ->
      path = request_path(assigns)

      assigns
      |> Map.put(:current_path, path)
      |> Map.put(:language_path, TrWeb.Locale.switch_path(path, other_locale(), query(assigns)))
      |> root_template()
    end)
  end

  # Any other status renders as plain text based on the template name; for
  # example, "403.html" becomes "Forbidden".
  def render(template, _assigns) do
    Phoenix.Controller.status_message_from_template(template)
  end

  defp in_path_locale(assigns, template) do
    Gettext.with_locale(TrWeb.Gettext, path_locale(request_path(assigns)), fn ->
      assigns |> template.() |> Phoenix.HTML.Safe.to_iodata() |> Phoenix.HTML.raw()
    end)
  end

  # An error page may also have no session, current user or flash behind it;
  # the layout needs only the locale and the request path.
  defp locale, do: TrWeb.Locale.normalize(Gettext.get_locale(TrWeb.Gettext))

  defp other_locale, do: TrWeb.Locale.other(locale())

  defp request_path(%{conn: %Plug.Conn{request_path: path}}), do: path
  defp request_path(_assigns), do: nil

  defp query(%{conn: %Plug.Conn{query_string: query}}), do: query
  defp query(_assigns), do: nil

  defp path_locale("/" <> path) do
    case String.split(path, "/", parts: 2) do
      [segment | _] when segment in @locales -> segment
      _ -> locale()
    end
  end

  defp path_locale(_path), do: locale()
end
