defmodule Tr.Blog.PostMarkupTest do
  @moduledoc """
  Markdown passes anything shaped like an HTML tag through as markup, so a placeholder written as
  `<image>` in a post's prose turns into an unknown element and disappears from the page.
  """
  use ExUnit.Case, async: true

  @html ~w(
    a abbr address area article aside audio b base bdi bdo blockquote body br button canvas
    caption cite code col colgroup data datalist dd del details dfn dialog div dl dt em embed
    fieldset figcaption figure footer form h1 h2 h3 h4 h5 h6 head header hgroup hr html i iframe
    img input ins kbd label legend li link main map mark menu meta meter nav noscript object ol
    optgroup option output p picture pre progress q rp rt ruby s samp script search section select
    slot small source span strong style sub summary sup table tbody td template textarea tfoot th
    thead time title tr track u ul var video wbr center font strike tt big acronym
  )

  @svg ~w(
    svg g defs symbol use path rect circle ellipse line polyline polygon text tspan textpath
    lineargradient radialgradient stop clippath mask pattern marker image foreignobject desc
    filter fegaussianblur feoffset feblend fecolormatrix feflood fecomposite femerge femergenode
    animate animatetransform set view
  )

  @known MapSet.new(@html ++ @svg)

  # Older posts whose command output or code sample sits outside a fence the markdown parser
  # recognises, so text such as `<none>` (kubectl output) or `<Utc>` (Rust generics) becomes an
  # element. Their text is the owner's and is left as written; any other post, or another tag in
  # these, fails.
  @allowed %{
    "kubernetes_local_playground_alternatives" => ~w(none),
    "kubernetes_image_policy_webhook_explained" => ~w(none eof),
    "kubernetes-permanent-port-forward" => ~w(forwardstate portforward u32 utc)
  }

  defp tags(nodes) when is_list(nodes), do: Enum.flat_map(nodes, &tags/1)
  defp tags({tag, _attrs, children}) when is_binary(tag), do: [tag | tags(children)]
  defp tags(_other), do: []

  defp document(post), do: Floki.parse_fragment!(post.body)

  test "every published post is checked, in both languages" do
    langs = Tr.Blog.published_posts() |> Enum.map(& &1.lang) |> Enum.uniq() |> Enum.sort()

    assert langs == ["en", "es"]
  end

  test "no published post renders an element that is not HTML or SVG" do
    offenders =
      for post <- Tr.Blog.published_posts(),
          allowed = Map.get(@allowed, post.id, []),
          unknown =
            post
            |> document()
            |> tags()
            |> Enum.uniq()
            |> Enum.reject(&(MapSet.member?(@known, &1) or &1 in allowed)),
          unknown != [] do
        "#{post.lang}/#{post.id}: " <> Enum.map_join(Enum.sort(unknown), " ", &"<#{&1}>")
      end

    assert offenders == [],
           "Put these placeholders in backticks so they show as text:\n" <>
             Enum.join(offenders, "\n")
  end

  test "the allowlist only names posts that still need it" do
    for {id, allowed} <- @allowed do
      posts = Enum.filter(Tr.Blog.published_posts(), &(&1.id == id))
      assert posts != [], "#{id} is no longer a published post"

      found = posts |> Enum.flat_map(&(&1 |> document() |> tags())) |> MapSet.new()

      for tag <- allowed do
        assert tag in found, "#{id} no longer renders <#{tag}>; drop it from the allowlist"
      end
    end
  end
end
