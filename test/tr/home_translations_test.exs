defmodule Tr.HomeTranslationsTest do
  use ExUnit.Case, async: true

  @po "priv/gettext/es/LC_MESSAGES/default.po"

  @home_sources [
    "lib/tr/company.ex",
    "lib/tr_web/components/layouts/home.html.heex",
    "lib/tr_web/controllers/page_html/home.html.heex"
  ]

  # The shared shell (nav, footer, flash, core components, the error layout and the strings the
  # scripts read) and every page moved onto the Lumen look.
  # (The Gettext backend itself is left out: its moduledoc shows a sample call.)
  @site_sources Enum.sort(
                  (Path.wildcard("lib/tr_web/**/*.ex") -- ["lib/tr_web/gettext.ex"]) ++
                    Path.wildcard("lib/tr_web/**/*.heex") ++ ["lib/tr/company.ex"]
                )

  defp home_messages do
    for %Expo.Message.Singular{} = message <- Expo.PO.parse_file!(@po).messages,
        home_message?(message),
        do: message
  end

  defp used_msgids do
    @home_sources
    |> Enum.flat_map(fn file ->
      ~r/gettext\(\s*"((?:[^"\\]|\\.)*)"\s*\)/s
      |> Regex.scan(File.read!(file), capture: :all_but_first)
      |> List.flatten()
    end)
    |> Enum.uniq()
  end

  defp home_message?(message) do
    message.references
    |> List.flatten()
    |> Enum.any?(fn {file, _line} -> file in @home_sources end)
  end

  test "every message the home templates and Tr.Company use is in the es catalogue" do
    used = used_msgids()
    catalogued = home_messages() |> Enum.map(&IO.iodata_to_binary(&1.msgid)) |> MapSet.new()

    refute Enum.empty?(used)

    for msgid <- used do
      assert msgid in catalogued, "#{inspect(msgid)} is missing from the es catalogue"
    end
  end

  test "every msgid the home page uses has a Spanish msgstr" do
    for message <- home_messages() do
      msgid = IO.iodata_to_binary(message.msgid)

      assert IO.iodata_to_binary(message.msgstr) != "",
             "es msgstr is empty for #{inspect(msgid)}"
    end
  end

  test "no home page entry is flagged fuzzy" do
    for message <- home_messages() do
      refute Enum.any?(message.flags, &("fuzzy" in &1)),
             "#{inspect(IO.iodata_to_binary(message.msgid))} is fuzzy"
    end
  end

  test "the home page description in the controller is translated" do
    message =
      Enum.find(Expo.PO.parse_file!(@po).messages, fn m ->
        IO.iodata_to_binary(m.msgid) =~ "Segfault is an independent software company."
      end)

    assert IO.iodata_to_binary(message.msgstr) =~ "Segfault es una empresa"
    refute Enum.any?(message.flags, &("fuzzy" in &1))
  end

  defp site_msgids do
    @site_sources
    |> Enum.flat_map(fn file ->
      source = File.read!(file)

      plain =
        ~r/(?<![dnp])gettext\(\s*"((?:[^"\\]|\\.)*)"/s
        |> Regex.scan(source, capture: :all_but_first)
        |> Enum.map(fn [msgid] -> {nil, msgid} end)

      contextual =
        ~r/pgettext\(\s*"((?:[^"\\]|\\.)*)",\s*"((?:[^"\\]|\\.)*)"/s
        |> Regex.scan(source, capture: :all_but_first)
        |> Enum.map(fn [context, msgid] -> {context, msgid} end)

      plain ++ contextual
    end)
    |> Enum.uniq()
  end

  defp catalogue(path) do
    Map.new(Expo.PO.parse_file!(path).messages, fn message ->
      context = if message.msgctxt, do: IO.iodata_to_binary(message.msgctxt)
      {{context, IO.iodata_to_binary(message.msgid)}, message}
    end)
  end

  describe "the shared shell and every page" do
    test "every message the site's templates and components use is translated, none fuzzy" do
      used = site_msgids()
      catalogue = catalogue(@po)

      assert length(used) > 200
      assert {nil, "Know how the system works before you ship it."} in used
      assert {nil, "Jump to a track"} in used
      assert {"registration lede", "Sign in"} in used

      for {context, msgid} = key <- used do
        # Escaped quotes and newlines in the source match the catalogue's decoded text.
        key = if String.contains?(msgid, "\\"), do: decode_key(key), else: key
        message = Map.get(catalogue, key)

        assert message, "#{inspect(msgid)} (#{inspect(context)}) is missing from the es catalogue"

        assert message.msgstr |> IO.iodata_to_binary() |> String.trim() != "",
               "es msgstr is empty for #{inspect(msgid)}"

        refute Enum.any?(message.flags, &("fuzzy" in &1)), "#{inspect(msgid)} is fuzzy"
      end
    end

    test "the form error messages are translated, plurals included" do
      for message <- Expo.PO.parse_file!("priv/gettext/es/LC_MESSAGES/errors.po").messages do
        texts =
          case message do
            %Expo.Message.Singular{msgstr: msgstr} -> [msgstr]
            %Expo.Message.Plural{msgstr: msgstr} -> Map.values(msgstr)
          end

        for text <- texts do
          assert text |> IO.iodata_to_binary() |> String.trim() != "",
                 "errors.po has no Spanish for #{inspect(IO.iodata_to_binary(message.msgid))}"
        end
      end
    end

    test "the account ledes read naturally in Rioplatense Spanish" do
      catalogue = catalogue(@po)

      text = fn key ->
        catalogue |> Map.fetch!(key) |> Map.get(:msgstr) |> IO.iodata_to_binary()
      end

      # "¿No tenés una cuenta? Registrate ahora."
      assert text.({nil, "Sign up"}) == "Registrate"
      assert text.({nil, "for an account now."}) == "ahora."
      # "¿Ya estás registrado? Iniciá sesión en tu cuenta ahora."
      assert text.({"registration lede", "Sign in"}) == "Iniciá sesión"
      assert text.({nil, "to your account now."}) == "en tu cuenta ahora."
      # The log in button keeps the infinitive.
      assert text.({nil, "Sign in"}) == "Iniciar sesión"
    end

    test "no Spanish string uses the usted form or drops its accents" do
      usted =
        ~r/\b(verifique|revise|ingrese|intente|acepte|su cuenta|su sesi[oó]n|sus preferencias|Aprende |Descubri |informacion|Politica|unicamente|Mas informacion)\b/u

      strings =
        Enum.flat_map(
          ["priv/gettext/es/LC_MESSAGES/default.po", "priv/gettext/es/LC_MESSAGES/errors.po"],
          fn path ->
            for %Expo.Message.Singular{msgstr: msgstr} <- Expo.PO.parse_file!(path).messages,
                do: IO.iodata_to_binary(msgstr)
          end
        )

      [_, cookie_es] = "assets/js/app.js" |> File.read!() |> String.split("      es: {", parts: 2)
      [cookie_es | _] = String.split(cookie_es, "      en: {", parts: 2)

      for text <- [cookie_es | strings] do
        refute text =~ usted,
               "usted form or missing accent in #{inspect(String.slice(text, 0, 80))}"
      end
    end
  end

  defp decode_key({context, msgid}) do
    {context, msgid |> String.replace("\\\"", "\"") |> String.replace("\\n", "\n")}
  end

  test "the headline parts keep the fixed Spanish" do
    translations =
      Map.new(Expo.PO.parse_file!(@po).messages, fn m ->
        {IO.iodata_to_binary(m.msgid), IO.iodata_to_binary(m.msgstr)}
      end)

    assert translations["Security-first software,"] == "Software con la seguridad primero,"
    assert translations["understood"] == "entendido"
    assert translations["in depth."] == "en profundidad."
  end
end
