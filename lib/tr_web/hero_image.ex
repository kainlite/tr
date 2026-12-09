defmodule TrWeb.HeroImage.Header do
  @moduledoc false

  @doc "Whether an image file's header declares transparency."
  def alpha?(
        <<0x89, "PNG\r\n", 0x1A, "\n", _len::32, "IHDR", _w::32, _h::32, _depth, type, _::binary>> =
          png
      ),
      do: type in [4, 6] or :binary.match(png, "tRNS") != :nomatch

  def alpha?(
        <<"RIFF", _size::binary-size(4), "WEBP", "VP8X", _len::binary-size(4), flags, _::binary>>
      ),
      do: Bitwise.band(flags, 0x10) != 0

  def alpha?(
        <<"RIFF", _size::binary-size(4), "WEBP", "VP8L", _len::binary-size(4), 0x2F,
          bits::little-32, _::binary>>
      ),
      do: Bitwise.band(bits, 0x10000000) != 0

  # An SVG (markup, with or without an XML prolog) has no background unless it draws one.
  def alpha?(<<"<", _::binary>>), do: true
  def alpha?(_other), do: false
end

defmodule TrWeb.HeroImage do
  @moduledoc """
  Which post images have a transparent background. A transparent logo drawn
  in dark ink disappears on the Night paper, so the post page sets such a hero
  on a light plate (`lumen-post__hero--plate`). The answer comes from each
  file's header (a PNG with an alpha channel or a tRNS chunk, a WebP with its
  alpha flag set, an SVG), read once when this module compiles.
  """

  @dir Path.expand("../../priv/static/images", __DIR__)

  @files @dir |> File.ls!() |> Enum.filter(&(Path.extname(&1) in ~w(.png .webp .svg)))

  for file <- @files, do: @external_resource(Path.join(@dir, file))

  @transparent for file <- @files,
                   TrWeb.HeroImage.Header.alpha?(File.read!(Path.join(@dir, file))),
                   into: MapSet.new(),
                   do: file

  @doc "Whether the post image `name` (as written in a post's `image`) has a transparent background."
  @spec transparent?(String.t() | nil) :: boolean()
  def transparent?(name) when is_binary(name), do: MapSet.member?(@transparent, name)
  def transparent?(_name), do: false
end
