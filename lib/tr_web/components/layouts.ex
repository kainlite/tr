defmodule TrWeb.Layouts do
  use TrWeb, :html

  embed_templates "layouts/*"

  defp html_lang do
    case Gettext.get_locale(TrWeb.Gettext) do
      locale when locale in ["en", "es"] -> locale
      _ -> "en"
    end
  end

  defp language_name("es"), do: "Español"
  defp language_name(_locale), do: "English"
end
