defmodule Tr.Blog.EnhanceTest do
  use ExUnit.Case, async: true

  alias Tr.Blog.Enhance

  test "slugify normalizes heading text" do
    assert Enhance.slugify("Hello World!") == "hello-world"
    assert Enhance.slugify("Core objects: Pods") == "core-objects-pods"
    assert Enhance.slugify("   ") == "section"
  end

  test "adds ids and hover anchors to headings and builds a toc" do
    {body, toc} = Enhance.process("<h2>Intro</h2><p>x</p><h3>Deep dive</h3>")

    assert body =~ ~s(<h2 id="intro">)
    assert body =~ ~s(<a class="tr-anchor" href="#intro")
    assert body =~ ~s(<h3 id="deep-dive">)

    assert [
             %{level: 2, id: "intro", text: "Intro", indent: 0},
             %{level: 3, id: "deep-dive", text: "Deep dive", indent: 1}
           ] = toc
  end

  test "names the heading anchor in the post's language" do
    {en, _toc} = Enhance.process("<h2>Intro</h2>", "en")
    {es, _toc} = Enhance.process("<h2>Intro</h2>", "es")

    assert en =~ ~s(<a class="tr-anchor" href="#intro" aria-label="Link to this section">#</a>)
    assert es =~ ~s(<a class="tr-anchor" href="#intro" aria-label="Enlace a esta sección">#</a>)
  end

  test "a Spanish post's anchors carry the Spanish name" do
    post = Tr.Blog.get_post_by_id!("es", "lets-talk-gitops")

    assert post.body =~ ~s(aria-label="Enlace a esta sección")
    refute post.body =~ "Link to this section"
  end

  test "deduplicates repeated heading ids" do
    {_body, toc} = Enhance.process("<h2>Setup</h2><h2>Setup</h2>")
    assert Enum.map(toc, & &1.id) == ["setup", "setup-2"]
  end

  test "strips inner markup for the slug and toc text" do
    {body, toc} = Enhance.process("<h5><strong>Hello</strong> there</h5>")
    assert body =~ ~s(id="hello-there")
    assert [%{text: "Hello there"}] = toc
  end

  test "turns GitHub-style alert blockquotes into callouts, keeping inner markup" do
    html = "<blockquote>\n<p>[!WARNING]\nNever run <code>rm -rf /</code>.</p>\n</blockquote>"
    {body, _toc} = Enhance.process(html)

    assert body =~ ~s(<div class="tr-callout tr-callout-warning">)
    assert body =~ ~s(<p class="tr-callout-title">Warning</p>)
    assert body =~ "<code>rm -rf /</code>"
    refute body =~ "[!WARNING]"
  end

  test "leaves ordinary blockquotes untouched" do
    {body, _toc} = Enhance.process("<blockquote>\n<p>just a quote</p>\n</blockquote>")
    assert body =~ "<blockquote>"
    refute body =~ "tr-callout"
  end

  test "folds kramdown image attribute lists onto the img tag" do
    # mirrors Earmark output: the literal {:...} text has escaped quotes
    html = ~s(<p><img src="/images/x.webp" alt="x" />{:class=&quot;mx-auto&quot;}</p>)
    {body, _toc} = Enhance.process(html)

    assert body =~ ~s(<img class="mx-auto" src="/images/x.webp" alt="x" />)
    refute body =~ "{:class"
    refute body =~ "&quot;"
  end

  test "keeps extra attributes (e.g. style) from the image attribute list" do
    html =
      ~s(<img src="/i/a.webp" alt="a">{:class=&quot;mx-auto&quot; style=&quot;max-height: 450px;&quot;})

    {body, _toc} = Enhance.process(html)

    assert body =~ ~s(class="mx-auto")
    assert body =~ ~s(style="max-height: 450px;")
    refute body =~ "{:"
  end

  @box ~s(<div class="tr-table" tabindex="0" role="region" aria-label="Scrollable table">)

  test "wraps every table in a focusable, named box that scrolls sideways, keeping the table intact" do
    table =
      "<table>\n<thead>\n<tr><th>a</th></tr>\n</thead>\n<tbody><tr><td>1</td></tr></tbody>\n</table>"

    {body, _toc} = Enhance.process("<p>x</p>\n" <> table <> "\n<p>y</p>\n" <> table)

    assert body ==
             "<p>x</p>\n" <> @box <> table <> "</div>\n<p>y</p>\n" <> @box <> table <> "</div>"
  end

  test "names the box in the post's language" do
    {body, _toc} = Enhance.process("<table><tr><td>1</td></tr></table>", "es")

    assert body =~
             ~s(<div class="tr-table" tabindex="0" role="region" aria-label="Tabla desplazable">)
  end

  test "wraps a table that carries attributes, and keeps them and the column alignment" do
    md = "| a | b |\n|:--|--:|\n| 1 | 2 |\n"
    html = String.replace(Earmark.as_html!(md), "<table>", ~s(<table class="x">))

    {body, _toc} = Enhance.process(html)

    assert body =~ @box <> ~s(<table class="x">)
    assert body =~ ~s(style="text-align: left;")
    assert body =~ ~s(style="text-align: right;")
    assert length(Regex.scan(~r/class="tr-table"/, body)) == 1
    assert body =~ ~r{</table>\s*</div>}
  end

  test "wraps a table inside a list item" do
    {body, _toc} =
      Enhance.process(Earmark.as_html!("* item\n\n  | a | b |\n  |---|---|\n  | 1 | 2 |\n"))

    assert body =~ ~r{<li>.*#{Regex.escape(@box)}\s*<table>.*</table></div>.*</li>}s
  end

  test "wraps a table inside a callout" do
    {body, _toc} =
      Enhance.process(
        Earmark.as_html!("> [!NOTE]\n> Look:\n>\n> | a | b |\n> |---|---|\n> | 1 | 2 |\n")
      )

    assert body =~ ~s(<div class="tr-callout tr-callout-note">)

    assert body =~
             ~r{<div class="tr-callout-body">.*#{Regex.escape(@box)}\s*<table>.*</table></div>}s

    refute body =~ "[!NOTE]"
  end

  test "leaves a literal <table> in a code span or a fenced block alone" do
    md = "Use `<table>` here.\n\n```html\n<table><tr><td>x</td></tr></table>\n```\n"
    {body, _toc} = Enhance.process(Earmark.as_html!(md))

    assert body =~ ~s(<code class="inline">&lt;table&gt;</code>)
    assert body =~ "&lt;table&gt;&lt;tr&gt;"
    refute body =~ "tr-table"
  end

  test "leaves words that merely start with table alone" do
    {body, _toc} = Enhance.process("<tablet>no</tablet>")
    assert body == "<tablet>no</tablet>"
  end

  test "the one post with a table renders it inside the scrolling box" do
    for {lang, label} <- [{"en", "Scrollable table"}, {"es", "Tabla desplazable"}] do
      post = Tr.Blog.get_post_by_id!(lang, "lets-talk-gitops")
      box = ~s(<div class="tr-table" tabindex="0" role="region" aria-label="#{label}">)

      assert post.body =~ box <> "<table"
      refute post.body =~ ~r{(?<!#{Regex.escape(box)})<table}
    end
  end

  test "no headings yields an empty toc and unchanged body" do
    assert {"<p>plain</p>", []} = Enhance.process("<p>plain</p>")
  end
end
