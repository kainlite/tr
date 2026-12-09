defmodule TrWeb.Plugs.LocaleTest do
  use TrWeb.ConnCase, async: true

  alias TrWeb.Locale
  alias TrWeb.Plugs.Locale, as: LocalePlug

  describe "the plug" do
    test "assigns the locale from the path and the current path", %{conn: conn} do
      conn =
        %{conn | params: %{"locale" => "es"}, request_path: "/es/about"}
        |> LocalePlug.call(LocalePlug.init("en"))

      assert conn.assigns.locale == "es"
      assert conn.assigns.current_path == "/es/about"
    end

    test "falls back to the default locale and still assigns the current path", %{conn: conn} do
      conn =
        %{conn | params: %{}, request_path: "/blog/tags"}
        |> LocalePlug.call(LocalePlug.init("en"))

      assert conn.assigns.locale == "en"
      assert conn.assigns.current_path == "/blog/tags"
    end
  end

  describe "other/1 and normalize/1" do
    test "pair the two languages" do
      assert Locale.other("en") == "es"
      assert Locale.other("es") == "en"
    end

    test "treat an unknown locale as English" do
      assert Locale.normalize("fr") == "en"
      assert Locale.normalize(nil) == "en"
      assert Locale.normalize("es") == "es"
      assert Locale.other("fr") == "es"
    end
  end

  describe "switch_path/2" do
    test "swaps a leading locale segment" do
      assert Locale.switch_path("/en/blog/new-blog", "es") == "/es/blog/new-blog"
      assert Locale.switch_path("/es/contact", "en") == "/en/contact"
      assert Locale.switch_path("/es/blog/tags/elixir", "en") == "/en/blog/tags/elixir"
    end

    test "prefixes a path that has no locale segment" do
      assert Locale.switch_path("/blog", "es") == "/es/blog"
      assert Locale.switch_path("/labs", "es") == "/es/labs"
      assert Locale.switch_path("/users/log_in", "es") == "/es/users/log_in"
    end

    test "maps the home pages onto each other" do
      assert Locale.switch_path("/", "es") == "/es"
      assert Locale.switch_path("/en", "es") == "/es"
      assert Locale.switch_path("/es", "en") == "/en"
      assert Locale.switch_path(nil, "es") == "/es"
    end

    test "does not mistake a segment that only starts like a locale" do
      assert Locale.switch_path("/english", "es") == "/es"
      assert Locale.switch_path("/esperanto/blog", "en") == "/en"
    end

    test "falls back to the other home page when the swapped page does not exist" do
      assert Locale.switch_path("/admin/dashboard", "es") == "/es"
      assert Locale.switch_path("/users/confirm/some-token", "es") == "/es"
    end

    test "keeps the query string on a page and drops it on the fallback" do
      assert Locale.switch_path("/en/blog/search", "es", "q=kubernetes") ==
               "/es/blog/search?q=kubernetes"

      assert Locale.switch_path("/blog", "es", "") == "/es/blog"
      assert Locale.switch_path("/blog", "es", nil) == "/es/blog"
      assert Locale.switch_path("/admin/dashboard", "es", "comments=unapproved") == "/es"
    end

    test "a crafted path always yields a same-origin link into the other language" do
      crafted = [
        "//evil.com",
        "//evil.com/en/blog",
        "/en//x",
        "/en//evil.com",
        "/\\evil.com",
        "/en/\\evil.com",
        "\\\\evil.com",
        "/es/blog//new-blog",
        "evil.com"
      ]

      for path <- crafted, other <- ["en", "es"], query <- [nil, "q=%3Cscript%3E"] do
        link = Locale.switch_path(path, other, query)

        assert String.starts_with?(link, "/" <> other), "#{inspect(path)} gave #{link}"
        refute String.starts_with?(link, "//"), "#{inspect(path)} gave #{link}"
        refute link =~ "\\", "#{inspect(path)} gave #{link}"
        refute String.contains?(link, "//"), "#{inspect(path)} gave #{link}"
      end

      assert Locale.switch_path("/es/blog//new-blog", "en") == "/en/blog/new-blog"
    end
  end

  describe "the plug's language path" do
    test "is the same page in the other language, with the query string", %{conn: conn} do
      conn =
        %{
          conn
          | params: %{"locale" => "en"},
            request_path: "/en/blog/search",
            query_string: "q=elixir"
        }
        |> LocalePlug.call(LocalePlug.init("en"))

      assert conn.assigns.language_path == "/es/blog/search?q=elixir"
    end

    test "follows the default locale on a path without one", %{conn: conn} do
      conn =
        %{conn | params: %{}, request_path: "/about", query_string: ""}
        |> LocalePlug.call(LocalePlug.init("en"))

      assert conn.assigns.language_path == "/es/about"
    end
  end
end
