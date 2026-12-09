defmodule TrWeb.ScriptStringsTest do
  @moduledoc """
  The words the scripts build into markup come from the `tr-ui-strings` block, which the layouts
  render through Gettext. Each script keeps its English words as a fallback in a `const ENGLISH`
  object; these tests hold that object and `TrWeb.Layouts.ui_strings/1` to the same keys and the
  same English, and the Spanish to a real translation.
  """
  use TrWeb.ConnCase, async: true

  @scripts %{
    "assets/js/palette.js" => :palette,
    "assets/js/challenges/v86.js" => :terminal,
    "assets/js/challenges/scripted.js" => :challenge,
    "assets/js/challenges/index.js" => :challenge,
    "assets/js/mystery.js" => :mystery,
    "assets/js/labs-rewards.js" => :labs
  }

  # The English object of a script: `key: "text"` pairs, the text in double or single quotes.
  defp english(path) do
    [_, block] = path |> File.read!() |> String.split("const ENGLISH = {", parts: 2)
    [block | _] = String.split(block, "\n};", parts: 2)

    ~r/(\w+):\s*(?:"((?:[^"\\]|\\.)*)"|'((?:[^'\\]|\\.)*)')/
    |> Regex.scan(block, capture: :all_but_first)
    |> Map.new(fn
      [key, double] -> {String.to_atom(key), unescape(double)}
      [key, "", single] -> {String.to_atom(key), unescape(single)}
    end)
  end

  defp unescape(text), do: text |> String.replace(~S(\"), ~S(")) |> String.replace(~S(\'), "'")

  defp by_section do
    Enum.reduce(@scripts, %{}, fn {path, section}, acc ->
      Map.update(acc, section, english(path), &Map.merge(&1, english(path)))
    end)
  end

  test "every word a script falls back to is served under the same key, in the same English" do
    en = TrWeb.Layouts.ui_strings("en")

    for {section, words} <- by_section() do
      served = Map.fetch!(en, section)

      assert Map.keys(words) |> Enum.sort() == Map.keys(served) |> Enum.sort(),
             "#{section}: the scripts and ui_strings/1 name different words"

      for {key, text} <- words do
        assert served[key] == text,
               "#{section}.#{key}: #{inspect(served[key])} != #{inspect(text)}"
      end
    end
  end

  # Names the Spanish site uses as they are in English.
  @same_in_spanish [palette: :blog, palette: :labs, palette: :lab]

  test "every one of those words has its own Spanish" do
    en = TrWeb.Layouts.ui_strings("en")
    es = TrWeb.Layouts.ui_strings("es")

    for {section, words} <- by_section(), key <- Map.keys(words) do
      spanish = es |> Map.fetch!(section) |> Map.fetch!(key)

      assert String.trim(spanish) != ""

      if {section, key} in @same_in_spanish do
        assert spanish == en[section][key]
      else
        assert spanish != en[section][key], "#{section}.#{key} is not translated"
      end
    end
  end

  test "a filled-in value keeps its placeholder in both languages" do
    for locale <- ~w(en es) do
      strings = TrWeb.Layouts.ui_strings(locale)

      assert strings.challenge.step =~ "{n}"
      assert strings.challenge.step =~ "{total}"
      assert strings.challenge.hint_line =~ "{hint}"
      assert strings.challenge.help =~ "{help}"
      assert strings.challenge.mode_unavailable =~ "{mode}"
      assert strings.terminal.caching =~ "{done}"
      assert strings.terminal.caching =~ "{total}"
    end

    assert TrWeb.Layouts.ui_strings("es").challenge.step == "paso {n} / {total}"
  end

  test "no runner writes an English sentence into its markup any more" do
    for path <- Map.keys(@scripts) -- ["assets/js/palette.js"] do
      [_, code] = path |> File.read!() |> String.split("\n};", parts: 2)

      for literal <- [
            ">Hint<",
            ">Reset<",
            ">Verify<",
            ">Reboot<",
            ">Start over<",
            ~s("solved ✓"),
            "`step ${",
            ~s("hint: "),
            ~s("Copied markdown"),
            ~s("Copy failed"),
            "Name to put on the certificate",
            "Certificate of Completion",
            "Booting Linux…\"",
            "could not be loaded."
          ] do
        refute code =~ literal, "#{path} still writes #{inspect(literal)} itself"
      end
    end

    app = File.read!("assets/js/app.js")
    refute app =~ ~s(btn.innerText = "Copied!")
    assert app =~ ~s|uiStrings("code", { html_copied: "Copied!" }).html_copied|
  end

  describe "the search palette" do
    test "lists the nav's destinations: home, products, blog, labs, about and contact" do
      js = File.read!("assets/js/palette.js")

      for {label, url} <- [
            {"t.home", "`/${locale}`"},
            {"t.products", "`/${locale}#products`"},
            {"t.blog", "`/${locale}/blog`"},
            {"t.labs", "`/${locale}/labs`"},
            {"t.about", "`/${locale}/about`"},
            {"t.contact", "`/${locale}/contact`"}
          ] do
        assert js =~ "label: #{label}, kind: \"nav\", url: #{url}",
               "the palette has no #{label} entry for #{url}"
      end
    end

    test "names them in the page's language", %{conn: conn} do
      for {path, home, products, contact} <- [
            {"/en/blog", "Home", "Products", "Contact"},
            {"/es/blog", "Inicio", "Productos", "Contacto"}
          ] do
        [script] =
          conn
          |> get(path)
          |> html_response(200)
          |> Floki.parse_document!()
          |> Floki.find("script#tr-ui-strings")

        palette = script |> Floki.text(js: true) |> Jason.decode!() |> Map.fetch!("palette")

        assert palette["home"] == home
        assert palette["products"] == products
        assert palette["contact"] == contact
      end
    end

    test "every palette entry that is a page is a route", %{conn: _conn} do
      for locale <- ~w(en es),
          path <- ~w(/#{locale} /#{locale}/blog /#{locale}/blog/search /#{locale}/blog/tags
                     /#{locale}/labs /#{locale}/about /#{locale}/contact /#{locale}/privacy) do
        assert %{} = Phoenix.Router.route_info(TrWeb.Router, "GET", path, ""), path
      end
    end
  end
end
