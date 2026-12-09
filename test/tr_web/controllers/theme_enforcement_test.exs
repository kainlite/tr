defmodule TrWeb.ThemeEnforcementTest do
  @moduledoc """
  Colours and faces come only from assets/css/tokens.css. No file under lib/,
  assets/css/ or assets/js/ (nor the Tailwind config) may write down a colour
  (a hex value, rgb(), rgba(), hsl(), hsla() or an oklch() literal), use the
  retired terminal/accent/danger Tailwind colours or a Tailwind palette colour
  class, or name a font face. Output that cannot read CSS variables (the labs
  badge and the notification emails) takes its hex values from TrWeb.Tokens,
  which reads tokens.css when it compiles.

  The only exceptions are the allowlist below, each with its reason. A new
  entry is a design decision, not a way to make this test pass.
  """
  use ExUnit.Case, async: true

  @scanned ~w(
    lib/**/*.ex lib/**/*.exs lib/**/*.heex lib/**/*.eex
    assets/css/**/*.css assets/js/**/*.js assets/js/**/*.mjs
    assets/vendor/**/*.js assets/vendor/**/*.mjs assets/vendor/**/*.css
    assets/tailwind.config.js
  )

  @utilities ~w(text bg border ring fill stroke from to via divide outline decoration placeholder
                shadow caret accent)
  @palette ~w(zinc gray slate emerald yellow blue red green amber neutral stone orange lime teal
              cyan sky indigo violet purple fuchsia pink rose)
  @generic_families ~w(serif sans-serif monospace cursive fantasy system-ui ui-serif ui-sans-serif
                       ui-monospace inherit initial unset)

  @patterns %{
    hex: ~r/(?<![&\w])#(?:[0-9a-fA-F]{8}|[0-9a-fA-F]{6}|[0-9a-fA-F]{3,4})(?![\w-])/,
    colour_function: ~r/(?<![\w-])(?:rgba?|hsla?|oklch)\(/,
    retired_colour:
      ~r/(?<![\w-])(?:[\w-]+:)*(?:(?:#{Enum.join(@utilities, "|")})-(?:terminal|accent|danger)(?![\w])|(?:terminal|accent|danger)-(?:\d{2,3}|light|dim|muted|dark|DEFAULT)(?![\w-]))/,
    palette_class:
      ~r/(?<![\w-])(?:[\w-]+:)*(?:(?:#{Enum.join(@utilities, "|")})-(?:#{Enum.join(@palette, "|")})-\d{2,3}|(?:text|bg|border|ring|fill|stroke|divide|outline|decoration)-(?:white|black))(?![\w-])/,
    font_face: :font_face
  }

  # Each entry: the files (a glob), the patterns it may use, the part of the file the exception
  # covers, and why.
  @allowlist [
    %{
      path: "assets/css/tokens.css",
      patterns: :all,
      region: :whole_file,
      reason:
        "the single source: every colour, the terminal palette, the code-syntax colours and the " <>
          "font faces are written down here, once, for Day (:root) and Night (.dark)"
    },
    %{
      path: "assets/css/cookieconsent.css",
      patterns: :all,
      region: {:before, "Everything above is the vendored CookieConsent"},
      reason:
        "the vendored CookieConsent 3.0.1 stylesheet, kept byte-identical; the site's own block " <>
          "after the marker comment sets every --cc-* variable from tokens and is scanned"
    },
    %{
      path: "assets/vendor/**",
      patterns: :all,
      region: :whole_file,
      reason:
        "third-party code (topbar, highlight.js, CookieConsent, xterm.js) is not edited; the site " <>
          "configures it from tokens instead (topbar's colour and the xterm theme are read at runtime)"
    }
  ]

  test "colours and faces come only from tokens.css, outside the explicit allowlist" do
    calibrate!()

    files =
      @scanned
      |> Enum.flat_map(&Path.wildcard/1)
      |> Enum.uniq()
      |> Enum.sort()

    assert Enum.any?(files, &String.ends_with?(&1, "assets/css/app.css"))
    assert Enum.any?(files, &String.ends_with?(&1, "lib/tr_web/components/layouts.ex"))

    {offences, used} =
      Enum.reduce(files, {[], MapSet.new()}, fn file, {offences, used} ->
        source = File.read!(file)
        {scanned, allowed_by} = scannable(file, source)

        found =
          for {name, line, match} <- violations(scanned), do: "#{file}:#{line}: #{name} #{match}"

        allowed =
          if allowed_by && violations(allowed_text(file, source)) != [],
            do: [allowed_by],
            else: []

        {offences ++ found, Enum.into(allowed, used)}
      end)

    assert offences == [],
           "colour or face written outside tokens.css (fix the code, do not widen the allowlist):\n" <>
             Enum.join(offences, "\n")

    # An entry that no longer excuses anything is removed, so the list cannot quietly grow stale.
    for entry <- @allowlist do
      assert entry.path in used,
             "allowlist entry #{entry.path} excuses nothing any more; remove it (#{entry.reason})"
    end
  end

  # The part of a file that is scanned, and the allowlist entry (if any) that excuses the rest.
  defp scannable(file, source) do
    case Enum.find(@allowlist, &match_path?(&1.path, file)) do
      nil -> {source, nil}
      %{region: :whole_file, path: path} -> {"", path}
      %{region: {:before, marker}, path: path} -> {after_marker(source, marker), path}
    end
  end

  defp allowed_text(file, source) do
    case Enum.find(@allowlist, &match_path?(&1.path, file)) do
      %{region: :whole_file} -> source
      %{region: {:before, marker}} -> source |> String.split(marker, parts: 2) |> hd()
    end
  end

  defp after_marker(source, marker) do
    case String.split(source, marker, parts: 2) do
      [_vendor, own] ->
        own

      [_] ->
        flunk("the marker #{inspect(marker)} is gone, so the vendored part cannot be told apart")
    end
  end

  defp match_path?(glob, file) do
    regex =
      glob
      |> Regex.escape()
      |> String.replace("\\*\\*", ".*")
      |> String.replace("\\*", "[^/]*")

    Regex.match?(~r/(^|\/)#{regex}$/, file)
  end

  defp violations(text) do
    Enum.flat_map(@patterns, fn
      {:font_face, :font_face} ->
        font_faces(text)

      {name, regex} ->
        for [{at, len}] <- Regex.scan(regex, text, return: :index), do: hit(text, name, at, len)
    end)
  end

  defp hit(text, name, at, len) do
    line = text |> binary_part(0, at) |> String.split("\n") |> length()
    {name, line, binary_part(text, at, len)}
  end

  # A font-family may name only generic families or come from a token: in CSS and style strings
  # (`font-family: ...;`), in SVG or HTML attributes (`font-family="..."`) and in JS string literals
  # (`fontFamily: "..."`). A value read from a token at runtime (a call, var(--font-*), or a value
  # interpolated from code) is not a literal and passes.
  defp font_faces(text) do
    forms = [
      ~r/font-family\s*:\s*([^;}\n]+)/,
      ~r/font-family\s*=\s*["']([^"']*)["']/,
      ~r/fontFamily\s*[:=]\s*["'`]([^"'`]*)["'`]/
    ]

    shorthand = ~r/(?<![\w-])font\s*:\s*[^;{}\n]*["'][^"'\n]+["']/

    families =
      for form <- forms,
          [{at, len}, {v_at, v_len}] <- Regex.scan(form, text, return: :index),
          value = String.trim(binary_part(text, v_at, v_len)),
          not token_value?(value),
          not generic_only?(value),
          do: hit(text, :font_face, at, len)

    quoted =
      for [{at, len}] <- Regex.scan(shorthand, text, return: :index),
          do: hit(text, :font_face, at, len)

    families ++ quoted
  end

  defp token_value?(value) do
    value == "" or String.starts_with?(value, ["var(--font-", "\#{", "${", "{", "["])
  end

  defp generic_only?(value) do
    value
    |> String.split(",")
    |> Enum.map(&(&1 |> String.trim() |> String.trim("'") |> String.trim("\"")))
    |> Enum.all?(&(&1 in @generic_families))
  end

  # The detector itself must catch every form it promises to catch and leave tokens alone.
  defp calibrate! do
    caught = [
      "color: #ff8c3f;",
      "fill=\"#fff\"",
      "background: rgba(0, 0, 0, .3)",
      "color: hsl(120 50% 50%)",
      "color: oklch(76% 0.17 50)",
      ~s(class="bg-terminal-900 text-zinc-200"),
      ~s(class="dark:text-accent"),
      ~s(class="text-accent-light"),
      ~s(class="border-danger"),
      ~s(class="hover:bg-emerald-500"),
      ~s(class="text-white"),
      "font-family: 'Courier New', monospace;",
      ~s(.x { font-family: "Arial"; }),
      ~s(style="color: red; font-family: Georgia"),
      ~s(font-family="JetBrains Mono"),
      "fontFamily: \"Menlo\"",
      "font: 12px \"Geist Mono\", monospace;"
    ]

    for sample <- caught do
      assert violations(sample) != [], "the check misses #{inspect(sample)}"
    end

    left_alone = [
      "color: var(--color-accent-ink);",
      ~s(class="lumen-btn lumen-btn--danger lumen-status--danger text-lumen-ink"),
      ~S(href={"##{id}"} &#39; #products #track-git #cc-main),
      "background: color-mix(in oklch, var(--color-accent) 45%, transparent);",
      "font-family: var(--font-mono);",
      ~s(font-family="monospace"),
      "font-family: \#{@font_body};",
      "fontFamily,",
      "const fontFamily = tokenValue(\"--font-mono\");",
      "fontFamily: tokenFont(\"--font-body\"),",
      "--term-accent: x; .tr-callout-danger {}"
    ]

    for sample <- left_alone do
      assert violations(sample) == [], "the check wrongly flags #{inspect(sample)}"
    end
  end
end
