defmodule TrWeb.Integration.PostIntegrationTest do
  use TrWeb.FeatureCase, async: false
  use Wallaby.Feature
  use Phoenix.VerifiedRoutes, router: TrWeb.Router, endpoint: TrWeb.Endpoint

  import Wallaby.Query

  import TrWeb.TestHelpers
  import Tr.AccountsFixtures

  @send_button button("Send")

  describe "Blog articles" do
    setup %{} do
      password = valid_user_password()
      admin_user_fixture(%{password: password})

      :ok
    end

    test "has a big hero section", %{session: session} do
      post = Tr.Blog.get_latest_post("en", 1)

      session
      |> visit("/en/blog")
      |> find(css("div ##{Map.get(post, :id)}", count: 1))
      |> assert_has(css("h2", text: post.title))
    end

    test "has some articles", %{session: session} do
      session
      |> visit("/blog")
      |> find(css("div #upgrading-k3s-with-system-upgrade-controller", count: 1))
      |> assert_has(css("h2", text: "Upgrading K3S with system-upgrade-controller"))
    end

    def message(msg), do: css("p", text: msg)

    @sessions 3
    @tag :skip
    feature "That users can send messages to each other", %{sessions: [user1, user2, user3]} do
      page = ~p"/blog/upgrading-k3s-with-system-upgrade-controller"

      log_in({:normal, user1})

      user1
      |> visit(page)

      user1
      |> fill_in(Query.text_field("Message"), with: "Hello user2!")

      user1
      |> click(@send_button)

      log_in({:normal, user2})

      user2
      |> visit(page)
      |> assert_has(
        Query.css("p", text: "Comment hidden, awaiting moderation...", minimum: 1, wait: 10_000)
      )
      |> click(Query.link("Reply", wait: 10_000))

      user2
      |> fill_in(Query.text_field("Message"), with: "Hello user1!")

      user2
      |> click(@send_button)

      user3
      |> visit(page)

      user1
      |> assert_has(Query.css("p", text: "Comment hidden, awaiting moderation...", count: 2))
      |> assert_has(css("span", text: "ONLINE: 3"))

      comments = Tr.Post.get_unapproved_comments()

      for coment <- comments do
        Tr.Post.approve_comment(coment)
      end

      user2
      |> visit(page)
      |> assert_has(message("Hello user2!"))
      |> assert_has(css("span", text: "ONLINE: 3"))

      user3
      |> visit(page)
      |> assert_has(message("Hello user1!"))
      |> assert_has(message("Hello user2!"))
      |> assert_has(css("p", text: "Please sign in to be able to write comments"))
      |> assert_has(css("span", text: "ONLINE: 3"))
    end

    test "a long post gets a TOC rail with the section being read and copy bars on its code",
         %{session: session} do
      post =
        Tr.Blog.get_post_by_id!(
          "en",
          "breaking-and-defending-kubernetes-attacking-your-own-cluster"
        )

      session
      |> resize_window(1440, 900)
      |> visit("/en/blog/#{post.id}")
      |> assert_has(css("nav[data-toc=rail] a.lumen-toc__link", count: length(post.toc)))
      |> assert_has(css(".lumen-prose pre .lumen-code__bar button.lumen-code__copy", minimum: 1))
      |> execute_script(
        "window.scrollTo(0, document.getElementById('building-the-lab').offsetTop)"
      )
      |> assert_has(css("nav[data-toc=rail] a.tr-toc-active[data-toc-id='building-the-lab']"))
    end

    test "back at the top of a long post, the TOC rail shows its start again", %{
      session: session
    } do
      rail = "document.querySelector(\"nav[data-toc='rail']\")"

      session =
        session
        |> resize_window(1440, 900)
        |> visit("/en/blog/devops-from-zero-to-hero-dns-tls-and-networking")
        |> assert_has(css("[data-phx-main].phx-connected"))
        |> assert_has(css("nav[data-toc=rail] a.lumen-toc__link", minimum: 20))

      assert eventually(session, "return #{rail}.scrollHeight > #{rail}.clientHeight;"),
             "the rail is not long enough to scroll at this size"

      execute_script(session, "window.scrollTo(0, document.documentElement.scrollHeight)")

      assert eventually(session, "return #{rail}.scrollTop > 0;"),
             "reading the end of the post did not scroll the rail"

      execute_script(session, "window.scrollTo(0, 0)")

      assert eventually(
               session,
               "return #{rail}.scrollTop === 0 && !document.querySelector('nav[data-toc=rail] .tr-toc-active');"
             ),
             "the rail stayed scrolled after returning to the top"
    end

    test "an user can react to a post", %{session: session} do
      page = ~p"/blog/upgrading-k3s-with-system-upgrade-controller"

      log_in({:normal, session})

      session
      |> visit(page)
      |> click(link("hero-heart-link"))
      |> assert_has(css("#hero-heart-link span", text: "1"))
    end

    test "an user can remove their reaction to a post", %{session: session} do
      page = ~p"/blog/upgrading-k3s-with-system-upgrade-controller"

      log_in({:normal, session})

      session
      |> visit(page)
      |> click(link("hero-heart-link"))
      |> assert_has(css("#hero-heart-link span", text: "1"))
      |> click(link("hero-heart-link"))
      |> assert_has(css("#hero-heart-link span", text: "0"))
      |> assert_has(css("#hero-rocket-launch-link span", text: "0"))
      |> assert_has(css("#hero-hand-thumb-up-link span", text: "0"))
    end
  end

  # Polls a script until it returns true, for state the page settles into on a later frame.
  defp eventually(session, script, tries \\ 30) do
    Wallaby.Browser.execute_script(session, script, fn value -> send(self(), {:js, value}) end)

    value =
      receive do
        {:js, value} -> value
      after
        5_000 -> flunk("execute_script returned nothing for: #{script}")
      end

    cond do
      value == true ->
        true

      tries <= 1 ->
        false

      true ->
        Process.sleep(100)
        eventually(session, script, tries - 1)
    end
  end
end
