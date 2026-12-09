defmodule Tr.Blog.Enhance do
  @moduledoc """
  Compile-time post-processing of a rendered post body (the HTML Earmark
  produced). Adds stable `id`s + hover anchor links to headings, extracts a
  table of contents, turns GitHub-style alert blockquotes
  (`> [!WARNING]`) into styled callout boxes, and wraps tables in a box that
  scrolls sideways on narrow screens.

  Pure string work (Floki is test-only here), which is fine for Earmark's
  well-formed output.
  """

  @heading_re ~r{<(h[2-6])([^>]*)>(.*?)</h[2-6]>}s
  # Kramdown-style attribute lists (e.g. `![alt](img){:class="mx-auto"}`) that
  # Earmark leaves as literal text after the <img>. Fold them onto the tag.
  @img_attr_re ~r/<img([^>]*?)\s*\/?>\s*\{:\s*([^}]*?)\}/
  @table_re ~r{<table[\s>].*?</table>}s
  @callout_re ~r{<blockquote>\s*<p>\s*\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION|DANGER)\]\s*\n?(.*?)</blockquote>}is
  @callout_titles %{
    "note" => "Note",
    "tip" => "Tip",
    "important" => "Important",
    "warning" => "Warning",
    "caution" => "Caution",
    "danger" => "Danger"
  }

  # Accessible names the post HTML carries, in the post's language; English is the default.
  @table_labels %{"es" => "Tabla desplazable"}
  @anchor_labels %{"es" => "Enlace a esta sección"}

  @doc """
  Returns `{enhanced_html, toc}` where `toc` is a list of
  `%{level: integer, text: String.t(), id: String.t()}` in document order.
  `lang` names the post's language, for the accessible names of the heading
  anchors and the table box.
  """
  def process(html, lang \\ "en")

  def process(html, lang) when is_binary(html) do
    anchor_label = Map.get(@anchor_labels, lang, "Link to this section")

    {entries, _used} =
      @heading_re
      |> Regex.scan(html)
      |> Enum.map_reduce(%{}, fn [whole, tag, attrs, inner], used ->
        level = tag |> String.trim_leading("h") |> String.to_integer()
        text = strip_tags(inner)
        {id, used} = unique_id(slugify(text), used)

        new =
          ~s(<#{tag}#{attrs} id="#{id}">#{inner}<a class="tr-anchor" href="##{id}" aria-label="#{anchor_label}">#</a></#{tag}>)

        {%{whole: whole, new: new, level: level, text: text, id: id}, used}
      end)

    body =
      entries
      |> Enum.reduce(html, fn %{whole: w, new: n}, acc ->
        String.replace(acc, w, n, global: false)
      end)
      |> callouts()
      |> image_attrs()
      |> wrap_tables(lang)

    levels = Enum.map(entries, & &1.level)
    min_level = if levels == [], do: 2, else: Enum.min(levels)

    toc =
      Enum.map(entries, fn e ->
        %{level: e.level, indent: min(e.level - min_level, 3), text: e.text, id: e.id}
      end)

    {body, toc}
  end

  def process(html, _lang), do: {html, []}

  defp image_attrs(body) do
    Regex.replace(@img_attr_re, body, fn _full, attrs, attrlist ->
      # Earmark escaped the quotes in the literal `{:class="..."}` text.
      cleaned =
        attrlist
        |> String.trim()
        |> String.replace("&quot;", "\"")
        |> String.replace("&#39;", "'")

      ~s(<img #{cleaned} #{String.trim(attrs)} />)
    end)
  end

  # A wide table scrolls inside its own box instead of widening the page. The wrapper does the
  # scrolling so the table itself keeps `display: table` and its table semantics; being a scroll
  # region, it takes keyboard focus and a name so keyboard and screen-reader users can reach it.
  defp wrap_tables(body, lang) do
    label = Map.get(@table_labels, lang, "Scrollable table")

    Regex.replace(
      @table_re,
      body,
      ~s(<div class="tr-table" tabindex="0" role="region" aria-label="#{label}">\\0</div>)
    )
  end

  defp callouts(body) do
    Regex.replace(@callout_re, body, fn _full, type, inner ->
      key = String.downcase(type)
      title = Map.get(@callout_titles, key, "Note")

      ~s(<div class="tr-callout tr-callout-#{key}">) <>
        ~s(<p class="tr-callout-title">#{title}</p>) <>
        ~s(<div class="tr-callout-body"><p>#{inner}</div></div>)
    end)
  end

  @doc "Slugify heading text into a URL fragment."
  def slugify(text) do
    slug =
      text
      |> String.downcase()
      |> String.replace(~r/[^a-z0-9\s-]/u, "")
      |> String.replace(~r/[\s-]+/, "-")
      |> String.trim("-")

    if slug == "", do: "section", else: slug
  end

  defp unique_id(base, used) do
    case Map.get(used, base) do
      nil -> {base, Map.put(used, base, 1)}
      n -> {"#{base}-#{n + 1}", Map.put(used, base, n + 1)}
    end
  end

  defp strip_tags(html) do
    html
    |> String.replace(~r/<[^>]+>/, "")
    |> String.replace("&amp;", "&")
    |> String.replace("&lt;", "<")
    |> String.replace("&gt;", ">")
    |> String.replace("&quot;", "\"")
    |> String.replace("&#39;", "'")
    |> String.trim()
  end
end
