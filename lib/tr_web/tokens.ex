defmodule TrWeb.Tokens do
  @moduledoc """
  The design tokens of `assets/css/tokens.css`, read when this module
  compiles, for output that cannot use CSS custom properties: the standalone
  labs badge and the HTML email notifications. Colours come out as sRGB hex
  (an OKLCH value outside the sRGB gamut is clipped per channel, as a browser
  does), and font tokens as their fallback stack. tokens.css stays the only place a colour or a face is
  written down.
  """

  @path Path.expand("../../assets/css/tokens.css", __DIR__)
  @external_resource @path

  @css File.read!(@path)

  [before_night, night_block] = String.split(@css, ".dark {", parts: 2)
  [_, day_block] = String.split(before_night, ":root {", parts: 2)

  parse = fn block ->
    ~r/(--[\w-]+):\s*([^;]+);/
    |> Regex.scan(block, capture: :all_but_first)
    |> Map.new(fn [name, value] -> {name, String.trim(value)} end)
  end

  @day parse.(day_block)
  # Night overrides the Day palette; anything it does not redefine (fonts, the terminal) is shared.
  @night Map.merge(@day, parse.(night_block))

  @type palette :: :day | :night

  @doc """
  The token `name` in `palette` as lowercase `#rrggbb`. Raises when the token
  is not an OKLCH colour defined in tokens.css.
  """
  @spec hex(palette(), String.t()) :: String.t()
  def hex(palette, name) do
    value = Map.fetch!(values(palette), name)

    case Regex.run(~r/^oklch\(([\d.]+)%\s+([\d.]+)\s+([\d.]+)\)$/, value) do
      [_, l, c, h] -> oklch_to_hex(number(l) / 100, number(c), number(h))
      nil -> raise ArgumentError, "#{name} is not an opaque OKLCH colour: #{value}"
    end
  end

  @doc """
  The font token `name` (`--font-display`, `--font-body`, `--font-mono`) as a
  CSS font-family list with single quotes, ready for a `style` attribute.
  """
  @spec font(String.t()) :: String.t()
  def font("--font-" <> _ = name), do: @day |> Map.fetch!(name) |> String.replace("\"", "'")

  defp values(:day), do: @day
  defp values(:night), do: @night

  defp number(text), do: text |> Float.parse() |> elem(0)

  defp oklch_to_hex(l, c, h) do
    rad = h * :math.pi() / 180
    {a, b} = {c * :math.cos(rad), c * :math.sin(rad)}

    l_ = :math.pow(l + 0.3963377774 * a + 0.2158037573 * b, 3)
    m_ = :math.pow(l - 0.1055613458 * a - 0.0638541728 * b, 3)
    s_ = :math.pow(l - 0.0894841775 * a - 1.2914855480 * b, 3)

    [
      4.0767416621 * l_ - 3.3077115913 * m_ + 0.2309699292 * s_,
      -1.2684380046 * l_ + 2.6097574011 * m_ - 0.3413193965 * s_,
      -0.0041960863 * l_ - 0.7034186147 * m_ + 1.7076147010 * s_
    ]
    |> Enum.map_join(&channel_hex/1)
    |> String.downcase()
    |> then(&("#" <> &1))
  end

  defp channel_hex(linear) do
    x = linear |> max(0.0) |> min(1.0)
    encoded = if x <= 0.0031308, do: 12.92 * x, else: 1.055 * :math.pow(x, 1 / 2.4) - 0.055
    encoded |> Kernel.*(255) |> round() |> Integer.to_string(16) |> String.pad_leading(2, "0")
  end
end
