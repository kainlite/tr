defmodule TrWeb.LabBadgeTest do
  use TrWeb.ConnCase, async: true

  # The badge is served on its own and embedded on other sites, so it cannot read the site's CSS
  # variables; its colours are the Night palette written out as hex. These are the tokens they stand for.
  @night_tokens %{
    paper_2: "--color-paper-2",
    paper_3: "--color-paper-3",
    control: "--color-control",
    ink: "--color-ink",
    ink_2: "--color-ink-2",
    accent: "--color-accent",
    accent_ink: "--color-accent-ink"
  }

  test "serves an SVG badge for a known track", %{conn: conn} do
    conn = get(conn, "/labs/badge/kubernetes.svg")

    assert conn |> get_resp_header("content-type") |> hd() =~ "image/svg+xml"
    body = response(conn, 200)
    assert body =~ "<svg"
    assert body =~ "SegFault Labs"
    assert body =~ "Learn Kubernetes"
    assert body =~ "✓"
  end

  test "renders an unknown track without crashing", %{conn: conn} do
    conn = get(conn, "/labs/badge/not-a-track.svg")
    body = response(conn, 200)
    assert body =~ "<svg"
    assert body =~ "unknown track"
  end

  test "a completed track is drawn in the Night accent with its ink", %{conn: conn} do
    body = conn |> get("/labs/badge/linux.svg") |> response(200)
    palette = TrWeb.PageController.badge_palette()

    assert body =~ ~s(fill="#{palette.paper_2}")
    assert body =~ ~s(fill="#{palette.accent}")
    assert body =~ ~s(fill="#{palette.accent_ink}")
    assert body =~ ~s(stroke="#{palette.control}")
  end

  test "an unknown track is drawn quiet, not in the accent", %{conn: conn} do
    body = conn |> get("/labs/badge/not-a-track.svg") |> response(200)
    palette = TrWeb.PageController.badge_palette()

    assert body =~ ~s(fill="#{palette.paper_3}")
    assert body =~ ~s(fill="#{palette.ink_2}")
    refute body =~ palette.accent
  end

  test "uses only Night palette colours and a generic font family", %{conn: conn} do
    allowed = TrWeb.PageController.badge_palette() |> Map.values()

    for slug <- ~w(linux kubernetes not-a-track) do
      body = conn |> get("/labs/badge/#{slug}.svg") |> response(200)

      for [hex] <- Regex.scan(~r/#[0-9a-fA-F]{3,8}\b/, body) do
        assert hex in allowed, "#{slug} badge uses #{hex}, which is not a Night palette colour"
      end

      refute body =~ ~r/rgba?\(|hsla?\(|oklch\(/

      assert [["monospace"]] =
               Regex.scan(~r/font-family="([^"]+)"/, body, capture: :all_but_first)
    end
  end

  test "its hex colours are the Night tokens of tokens.css" do
    [_, night] = "assets/css/tokens.css" |> File.read!() |> String.split(".dark {", parts: 2)

    for {key, token} <- @night_tokens do
      assert TrWeb.PageController.badge_palette()[key] == hex!(night, token),
             "badge #{key} does not match #{token} in the Night palette"
    end
  end

  defp hex!(block, token) do
    [_, l, c, h] =
      Regex.run(~r/#{Regex.escape(token)}:\s*oklch\(([\d.]+)%\s+([\d.]+)\s+([\d.]+)\)/, block)

    {l, c, h} = {to_float(l) / 100, to_float(c), to_float(h) * :math.pi() / 180}
    {a, b} = {c * :math.cos(h), c * :math.sin(h)}

    l_ = :math.pow(l + 0.3963377774 * a + 0.2158037573 * b, 3)
    m_ = :math.pow(l - 0.1055613458 * a - 0.0638541728 * b, 3)
    s_ = :math.pow(l - 0.0894841775 * a - 1.2914855480 * b, 3)

    [
      4.0767416621 * l_ - 3.3077115913 * m_ + 0.2309699292 * s_,
      -1.2684380046 * l_ + 2.6097574011 * m_ - 0.3413193965 * s_,
      -0.0041960863 * l_ - 0.7034186147 * m_ + 1.7076147010 * s_
    ]
    |> Enum.map_join(fn channel ->
      x = channel |> max(0.0) |> min(1.0)
      encoded = if x <= 0.0031308, do: 12.92 * x, else: 1.055 * :math.pow(x, 1 / 2.4) - 0.055
      encoded |> Kernel.*(255) |> round() |> Integer.to_string(16) |> String.pad_leading(2, "0")
    end)
    |> String.downcase()
    |> then(&("#" <> &1))
  end

  defp to_float(value), do: elem(Float.parse(value), 0)
end
