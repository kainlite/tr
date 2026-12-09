defmodule TrWeb.PostLiveTest do
  use TrWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Tr.AccountsFixtures

  describe "Blog articles" do
    setup %{conn: conn} do
      password = valid_user_password()
      user = confirmed_user_fixture(%{password: password})
      admin_user_fixture()

      %{conn: log_in_user(conn, user), user: user, password: password}
    end

    test "renders blog article", %{conn: conn} do
      {:ok, _lv, html} =
        conn
        |> live(~p"/blog/upgrading-k3s-with-system-upgrade-controller")

      assert html =~ "Upgrading K3S with system-upgrade-controller"
    end

    test "sends a comment", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/blog/upgrading-k3s-with-system-upgrade-controller")

      slug = "upgrading-k3s-with-system-upgrade-controller"

      result =
        form(lv, "#comment_form", %{
          "comment" => %{
            "body" => "some random comment33",
            "slug" => slug
          }
        })

      render_submit(result)

      comments = Tr.Post.get_comments_for_post(slug)

      assert Enum.count(comments) == 1
      assert hd(comments).body =~ "some random comment"
    end

    test "replies to a comment", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/blog/upgrading-k3s-with-system-upgrade-controller")

      slug = "upgrading-k3s-with-system-upgrade-controller"

      # Post a parent comment
      result =
        form(lv, "#comment_form", %{
          "comment" => %{
            "body" => "some random comment33",
            "slug" => slug
          }
        })

      render_submit(result)

      # 1st reply: click reply to set parent_comment_id in socket assigns
      comments = Tr.Post.get_comments_for_post(slug)
      comment = hd(comments)

      lv
      |> element(~s([phx-click="prepare_comment_form"][phx-value-comment-id="#{comment.id}"]))
      |> render_click()

      resultreply =
        form(lv, "#comment_form", %{
          "comment" => %{
            "body" => "some random reply",
            "slug" => slug
          }
        })

      render_submit(resultreply)

      comments = Tr.Post.get_comments_for_post(slug)
      reply = Enum.find(comments, &(&1.body =~ "some random reply"))

      assert Enum.count(comments) == 2
      assert reply.parent_comment_id == comment.id

      # 2nd reply: click reply again on the parent comment
      lv
      |> element(~s([phx-click="prepare_comment_form"][phx-value-comment-id="#{comment.id}"]))
      |> render_click()

      resultreply2 =
        form(lv, "#comment_form", %{
          "comment" => %{
            "body" => "some random reply 2",
            "slug" => slug
          }
        })

      render_submit(resultreply2)

      comments = Tr.Post.get_comments_for_post(slug)
      reply2 = Enum.find(comments, &(&1.body =~ "some random reply 2"))

      assert Enum.count(comments) == 3
      assert reply2.parent_comment_id == comment.id
    end

    test "can like a post", %{conn: conn} do
      {:ok, lv, _html} =
        conn
        |> live(~p"/blog/upgrading-k3s-with-system-upgrade-controller")

      refute has_element?(lv, "#hero-heart-link.lumen-react--on")

      lv |> element("#hero-heart-link") |> render_click()

      assert has_element?(lv, "#hero-heart-link span", "1")
      assert has_element?(lv, "#hero-heart-link.lumen-react--on .hero-heart-solid")
    end

    test "a comment renders with its author, body and reply action", %{conn: conn} do
      slug = "upgrading-k3s-with-system-upgrade-controller"
      {:ok, lv, _html} = live(conn, ~p"/blog/#{slug}")

      lv
      |> form("#comment_form", %{"comment" => %{"body" => "a visible comment", "slug" => slug}})
      |> render_submit()

      {:ok, _lv, html} = live(conn, ~p"/blog/#{slug}")
      doc = Floki.parse_document!(html)

      [comment] = Floki.find(doc, ".lumen-comments article.lumen-comment")
      assert Floki.text(Floki.find(comment, ".lumen-comment__name")) =~ "@"

      assert Floki.text(Floki.find(comment, ".lumen-comment__body--held")) =~
               "Comment hidden, awaiting moderation..."

      assert [_] = Floki.find(comment, "a.lumen-comment__action[phx-click=prepare_comment_form]")
    end

    test "the comment form shows its error state for an empty message", %{conn: conn} do
      slug = "upgrading-k3s-with-system-upgrade-controller"
      {:ok, lv, _html} = live(conn, ~p"/blog/#{slug}")

      html =
        lv
        |> form("#comment_form", %{"comment" => %{"body" => "", "slug" => slug}})
        |> render_submit()

      doc = Floki.parse_document!(html)

      assert Floki.text(Floki.find(doc, "#comment_form .lumen-error")) =~
               "Oops, something went wrong! Please check the errors below."

      assert [textarea] = Floki.find(doc, "#comment_form textarea[name='comment[body]']")
      assert Floki.attribute(textarea, "aria-invalid") == ["true"]
      assert textarea |> Floki.attribute("class") |> hd() =~ "lumen-input--invalid"
      assert Floki.text(Floki.find(doc, "#comment_form .lumen-field .lumen-error")) =~ "blank"
      assert Tr.Post.get_comments_for_post(slug) == []
    end

    test "replying shows the thread being answered and a way to clear it", %{conn: conn} do
      slug = "upgrading-k3s-with-system-upgrade-controller"
      {:ok, lv, _html} = live(conn, ~p"/blog/#{slug}")

      lv
      |> form("#comment_form", %{"comment" => %{"body" => "parent", "slug" => slug}})
      |> render_submit()

      [comment] = Tr.Post.get_comments_for_post(slug)
      {:ok, lv, _html} = live(conn, ~p"/blog/#{slug}")

      html =
        lv
        |> element(~s([phx-click="prepare_comment_form"][phx-value-comment-id="#{comment.id}"]))
        |> render_click()

      assert html =~ "Replying in thread ##{comment.id} as"
      assert has_element?(lv, ".lumen-comment-form__reply a[phx-click=clear_comment_form]")

      lv |> element("a[phx-click=clear_comment_form]") |> render_click()
      refute has_element?(lv, ".lumen-comment-form__reply")
    end

    test "cannot spoof user_id or self-approve a comment", %{conn: conn, user: user} do
      other = confirmed_user_fixture()
      slug = "upgrading-k3s-with-system-upgrade-controller"
      {:ok, lv, _html} = live(conn, ~p"/blog/#{slug}")

      # Simulate a crafted socket event bypassing the form fields.
      render_hook(lv, "save", %{
        "comment" => %{
          "body" => "mass-assignment attempt",
          "slug" => slug,
          "user_id" => other.id,
          "approved" => true
        }
      })

      [comment] = Tr.Post.get_comments_for_post(slug)
      assert comment.body == "mass-assignment attempt"
      assert comment.user_id == user.id
      refute comment.user_id == other.id
      refute comment.approved
    end

    test "cannot spoof user_id on a reaction", %{conn: conn, user: user} do
      slug = "upgrading-k3s-with-system-upgrade-controller"
      {:ok, lv, _html} = live(conn, ~p"/blog/#{slug}")

      render_hook(lv, "react", %{"value" => "heart", "slug" => slug, "user_id" => 999_999})

      assert Tr.Post.reaction_exists?(slug, "heart", user.id)
      refute Tr.Post.reaction_exists?(slug, "heart", 999_999)
    end
  end

  describe "SEO and engagement" do
    setup %{conn: conn} do
      password = valid_user_password()
      user = confirmed_user_fixture(%{password: password})
      admin_user_fixture()

      %{conn: log_in_user(conn, user), user: user, password: password}
    end

    test "renders og and twitter meta tags", %{conn: conn} do
      {:ok, _lv, html} =
        conn
        |> live(~p"/blog/upgrading-k3s-with-system-upgrade-controller")

      assert html =~ ~s(property="og:description")
      assert html =~ ~s(property="og:image")
      assert html =~ ~s(property="og:url")
      assert html =~ ~s(name="twitter:card")
      assert html =~ ~s(name="twitter:title")
    end

    test "renders reading time", %{conn: conn} do
      {:ok, _lv, html} =
        conn
        |> live(~p"/blog/upgrading-k3s-with-system-upgrade-controller")

      assert html =~ "min read"
    end

    test "renders related posts section", %{conn: conn} do
      {:ok, _lv, html} =
        conn
        |> live(~p"/blog/upgrading-k3s-with-system-upgrade-controller")

      assert html =~ "Related Posts"
    end

    test "renders share buttons", %{conn: conn} do
      {:ok, _lv, html} =
        conn
        |> live(~p"/blog/upgrading-k3s-with-system-upgrade-controller")

      assert html =~ "twitter.com/intent/tweet"
      assert html =~ "linkedin.com/sharing/share-offsite"
      assert html =~ "news.ycombinator.com/submitlink"
    end
  end

  describe "the post page in the Lumen look" do
    @slug "upgrading-k3s-with-system-upgrade-controller"

    setup %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/en/blog/#{@slug}")
      %{doc: Floki.parse_document!(html), post: Tr.Blog.get_post_by_id!("en", @slug)}
    end

    test "the header carries the tags, the title in its own case, a meta line and the hero image",
         %{doc: doc, post: post} do
      [head] = Floki.find(doc, "#post-article header.lumen-post__head")

      tags = Floki.find(head, "ul.lumen-tags a.lumen-tag")
      assert length(tags) == length(post.tags)

      assert head |> Floki.find("h1.lumen-post__title") |> Floki.text() |> String.trim() ==
               post.title

      meta = head |> Floki.find(".lumen-post__meta") |> Floki.text()
      assert meta =~ "min read"
      assert meta =~ post.author

      assert [_] =
               Floki.find(
                 head,
                 ".lumen-post__meta time[datetime='#{Date.to_iso8601(post.date)}']"
               )

      assert Floki.attribute(head, "figure.lumen-post__hero img", "src") == [
               "/images/#{post.image}"
             ]
    end

    test "the post's tags show no counts; the tags index keeps them", %{conn: conn, doc: doc} do
      assert [_ | _] = Floki.find(doc, ".lumen-post__head .lumen-tag")
      assert Floki.find(doc, ".lumen-post__head .lumen-tag .lumen-meta") == []

      index = conn |> get(~p"/en/blog/tags") |> html_response(200) |> Floki.parse_document!()
      assert [_ | _] = Floki.find(index, "main .lumen-tag .lumen-meta")
    end

    test "the article body is followed straight by the comments, with no donation card", %{
      doc: doc
    } do
      [body] = Floki.find(doc, ".lumen-post__body")

      assert body |> Floki.children() |> Enum.map(&Floki.attribute(&1, "class")) == [
               ["lumen-prose"]
             ]

      assert Floki.find(doc, "aside.lumen-support") == []
      refute Floki.raw_html(doc) =~ "buymeacoffee"
      assert [_] = Floki.find(doc, ".lumen-post__after #post-comments-title")
    end

    test "a post whose image is a generic logo shows no hero", %{conn: conn} do
      post = Tr.Blog.get_post_by_id!("en", "go-echobot")
      assert post.image =~ ~r/^logo/

      {:ok, _lv, html} = live(conn, ~p"/en/blog/#{post.id}")
      assert html |> Floki.parse_document!() |> Floki.find("figure.lumen-post__hero") == []
    end

    test "the body is lumen-prose and the page carries no terminal or zinc classes", %{doc: doc} do
      assert [_ | _] = Floki.find(doc, "#post-article .lumen-prose h5[id]")

      classes =
        doc
        |> Floki.find("main [class]")
        |> Enum.flat_map(&Floki.attribute(&1, "class"))
        |> Enum.flat_map(&String.split/1)

      offenders =
        Enum.filter(
          classes,
          &(&1 =~ ~r/(terminal-|zinc-|accent-light|^dark:|text-accent|bg-accent)/)
        )

      assert offenders == []
    end

    test "a post with headings gets the TOC rail and the collapsed list, one link per heading",
         %{doc: doc, post: post} do
      ids = Enum.map(post.toc, & &1.id)
      assert ids != []

      rail = Floki.find(doc, ".lumen-post__layout > aside.lumen-post__rail nav[data-toc=rail]")

      inline =
        Floki.find(doc, ".lumen-post__layout > details.lumen-toc-inline > nav[data-toc=inline]")

      assert [_] = rail
      assert [_] = inline

      for toc <- [rail, inline] do
        assert Floki.attribute(toc, "a.lumen-toc__link", "data-toc-id") == ids
        assert Floki.attribute(toc, "a.lumen-toc__link", "href") == Enum.map(ids, &("#" <> &1))
      end
    end

    test "the scroll-spy hook and the heading ids it marks survive", %{doc: doc, post: post} do
      assert [article] = Floki.find(doc, "article#post-article[phx-hook=ReadingProgress]")
      assert [_] = Floki.find(doc, ".lumen-progress [data-role=bar]")

      for %{id: id} <- post.toc do
        assert [_] = Floki.find(article, ".lumen-prose ##{id} > a.tr-anchor[href='##{id}']")
      end
    end

    test "comments, sign-off and related posts sit after the article", %{doc: doc} do
      assert [_] = Floki.find(doc, ".lumen-post__after section h2#post-comments-title")
      assert doc |> Floki.find(".lumen-online") |> Floki.text() =~ "Online: "
      assert [_] = Floki.find(doc, ".lumen-post__after .lumen-post__sign time")

      related = Floki.find(doc, ".lumen-post__after .lumen-rows article.lumen-row h3 a")
      assert length(related) == 3
    end

    test "the reactions and share links keep their ids and targets", %{doc: doc} do
      for id <- ~w(hero-rocket-launch-link hero-heart-link hero-hand-thumb-up-link) do
        assert [_] =
                 Floki.find(doc, ".lumen-post__reactions a.lumen-react##{id}[phx-click=react]")
      end

      assert length(Floki.find(doc, ".lumen-share a[target=_blank][rel='noopener noreferrer']")) ==
               3
    end
  end

  describe "transparent heroes" do
    test "a transparent logo sits on the light plate; a photo-like hero does not", %{conn: conn} do
      {:ok, _lv, gitops} = live(conn, ~p"/en/blog/lets-talk-gitops")

      assert [_] =
               gitops
               |> Floki.parse_document!()
               |> Floki.find("figure.lumen-post__hero.lumen-post__hero--plate")

      {:ok, _lv, bd} =
        live(conn, ~p"/en/blog/breaking-and-defending-kubernetes-attacking-your-own-cluster")

      document = Floki.parse_document!(bd)
      assert [_] = Floki.find(document, "figure.lumen-post__hero")
      assert Floki.find(document, ".lumen-post__hero--plate") == []
    end

    test "TrWeb.HeroImage reads transparency from the file header" do
      for transparent <-
            ~w(gitops.png github-logo.webp terraform.webp kubernetes.webp docker-logo.svg) do
        assert TrWeb.HeroImage.transparent?(transparent), "#{transparent} is transparent"
      end

      for opaque <- ~w(cybersecurity.webp devops.webp sre.png) do
        refute TrWeb.HeroImage.transparent?(opaque), "#{opaque} is opaque"
      end

      refute TrWeb.HeroImage.transparent?(nil)
      refute TrWeb.HeroImage.transparent?("no-such-file.png")
    end

    test "the plate is a token, light in both palettes" do
      tokens = File.read!("assets/css/tokens.css")
      [day, night] = String.split(tokens, ".dark {", parts: 2)

      assert day =~ "--color-plate: oklch(94.5% 0.01 265);"
      assert night =~ "--color-plate: oklch(86% 0.01 265);"

      assert File.read!("assets/css/app.css") =~
               ~r/\.lumen \.lumen-post__hero--plate \{\s*background-color: var\(--color-plate\);/
    end
  end

  describe "show_hero?/1" do
    test "hides generic logos by file name, wherever they live" do
      refute TrWeb.PostLive.show_hero?("/images/logo.webp")
      refute TrWeb.PostLive.show_hero?("/images/logo-tutorials.png")
      refute TrWeb.PostLive.show_hero?("logo.webp")
    end

    test "shows any other image, even one with logo later in its name" do
      assert TrWeb.PostLive.show_hero?("/images/cybersecurity.webp")
      assert TrWeb.PostLive.show_hero?("kubernetes.webp")
      assert TrWeb.PostLive.show_hero?("docker-logo.svg")
    end

    test "shows nothing without an image" do
      refute TrWeb.PostLive.show_hero?(nil)
      refute TrWeb.PostLive.show_hero?("")
    end
  end

  describe "the table of contents component" do
    test "renders nothing for a post without headings" do
      for variant <- [:rail, :inline] do
        html = render_component(&TrWeb.PostLive.toc/1, entries: [], variant: variant)
        assert String.trim(html) == ""
      end
    end

    test "indents entries by their level" do
      entries = [
        %{id: "a", text: "Top", indent: 0, level: 2},
        %{id: "b", text: "Nested", indent: 1, level: 3}
      ]

      doc =
        render_component(&TrWeb.PostLive.toc/1, entries: entries, variant: :rail)
        |> Floki.parse_fragment!()

      assert Floki.attribute(doc, "li", "class") == [
               "lumen-toc__item lumen-toc__item--i0",
               "lumen-toc__item lumen-toc__item--i1"
             ]
    end
  end

  describe "the sponsor-only feature, switched off" do
    test "no published post is sponsor-only, future-dated ones included" do
      flagged =
        for path <- Path.wildcard("priv/posts/**/*.md"),
            {attrs, _body} <- MultiParser.parse(path, File.read!(path)),
            attrs[:published] == true and attrs[:sponsored] == true,
            do: {path, attrs[:lang]}

      assert flagged == []
    end

    test "the once-sponsored course announcement renders whole for a signed-out reader", %{
      conn: conn
    } do
      for locale <- ~w(en es) do
        {:ok, _lv, html} = live(conn, ~p"/#{locale}/blog/upcoming-courses")
        doc = Floki.parse_document!(html)

        assert doc
               |> Floki.find(".lumen-post__body > *")
               |> Enum.map(&(&1 |> Floki.attribute("class") |> hd())) == ["lumen-prose"],
               "#{locale}/upcoming-courses body is not the plain prose"

        assert Floki.find(doc, ".lumen-post__gate") == []
        refute html =~ "github.com/sponsors"
        assert Floki.find(doc, ".lumen-post__body iframe") == []
      end
    end
  end

  describe "the sponsor gate, kept for a post flagged again" do
    setup do
      post =
        struct!(Tr.Blog.Post,
          id: "hypothetical-sponsored",
          lang: "en",
          author: "Gabriel Garrido",
          title: "A sponsored post",
          body: "<p>The public part.</p>",
          description: "",
          tags: [],
          date: ~D[2024-01-01],
          published: true,
          image: "",
          sponsored: true,
          video: ""
        )

      %{post: post}
    end

    test "a signed-out reader gets the public part, then the link to the sponsor's page", %{
      post: post
    } do
      doc =
        render_component(&TrWeb.PostLive.post_body/1, post: post, current_user: nil)
        |> Floki.parse_fragment!()

      assert doc
             |> Floki.find(".lumen-post__body > *")
             |> Enum.map(&(&1 |> Floki.attribute("class") |> hd())) == [
               "lumen-prose",
               "lumen-post__gate"
             ]

      assert Floki.text(Floki.find(doc, ".lumen-prose")) =~ "The public part."
      assert [gate] = Floki.find(doc, "p.lumen-post__gate")
      assert Floki.text(gate) =~ "To see the full page, please visit the"

      assert Floki.attribute(gate, "a", "href") == [
               "https://github.com/sponsors/kainlite#sponsors"
             ]
    end

    test "a signed-in reader who is not a sponsor gets the gate too", %{post: post} do
      user = %Tr.Accounts.User{github_username: "not-a-sponsor"}

      doc =
        render_component(&TrWeb.PostLive.post_body/1, post: post, current_user: user)
        |> Floki.parse_fragment!()

      assert [_] = Floki.find(doc, "p.lumen-post__gate")
      assert Floki.find(doc, "iframe") == []
    end

    test "the same post unflagged is plain prose", %{post: post} do
      doc =
        render_component(&TrWeb.PostLive.post_body/1,
          post: %{post | sponsored: false},
          current_user: nil
        )
        |> Floki.parse_fragment!()

      assert doc
             |> Floki.find(".lumen-post__body > *")
             |> Enum.map(&(&1 |> Floki.attribute("class") |> hd())) == ["lumen-prose"]
    end
  end

  describe "Annonymous users" do
    test "cannot comment as annonymous user", %{conn: conn} do
      {:ok, _lv, html} =
        conn
        |> live(~p"/blog/upgrading-k3s-with-system-upgrade-controller")

      assert html =~ "Please sign in to be able to write comments"
    end

    test "checks the presence counter", %{conn: conn} do
      {:ok, _lv, html} =
        conn
        |> live(~p"/blog/upgrading-k3s-with-system-upgrade-controller")

      assert html =~ "Online: 1"

      {:ok, _lv, html} =
        conn
        |> live(~p"/blog/upgrading-k3s-with-system-upgrade-controller")

      assert html =~ "Online: 2"
    end

    test "cannot like a post", %{conn: conn} do
      {:ok, lv, _html} =
        conn
        |> live(~p"/blog/upgrading-k3s-with-system-upgrade-controller")

      assert lv |> element("#hero-heart-link") |> render_click() =~ "You need to be logged in"
    end
  end
end
