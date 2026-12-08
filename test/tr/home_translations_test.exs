defmodule Tr.HomeTranslationsTest do
  use ExUnit.Case, async: true

  @po "priv/gettext/es/LC_MESSAGES/default.po"

  @home_sources [
    "lib/tr/company.ex",
    "lib/tr_web/components/layouts/home.html.heex",
    "lib/tr_web/controllers/page_html/home.html.heex"
  ]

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
