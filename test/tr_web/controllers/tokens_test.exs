defmodule TrWeb.TokensTest do
  use TrWeb.ConnCase, async: true

  alias TrWeb.Tokens

  describe "hex/2" do
    test "turns the Day and Night OKLCH tokens into sRGB hex" do
      assert Tokens.hex(:night, "--color-accent") == "#ff8c3f"
      assert Tokens.hex(:night, "--color-paper-2") == "#0c0f17"
      assert Tokens.hex(:night, "--color-ink") == "#f0f2f6"

      for palette <- [:day, :night],
          token <- ~w(--color-paper --color-ink --color-accent --color-accent-ink --color-rule) do
        assert Tokens.hex(palette, token) =~ ~r/^#[0-9a-f]{6}$/
      end

      refute Tokens.hex(:day, "--color-accent") == Tokens.hex(:night, "--color-accent")
    end

    test "shares what Night does not redefine, such as the terminal palette" do
      assert Tokens.hex(:day, "--term-bg") == Tokens.hex(:night, "--term-bg")
    end

    test "refuses a token that is not an opaque OKLCH colour" do
      assert_raise ArgumentError, fn -> Tokens.hex(:day, "--color-focus") end
      assert_raise ArgumentError, fn -> Tokens.hex(:day, "--color-grid") end
      assert_raise KeyError, fn -> Tokens.hex(:day, "--color-nope") end
    end
  end

  describe "font/1" do
    test "gives the token's stack with single quotes for a style attribute" do
      assert Tokens.font("--font-body") =~ ~r/^'Geist', /
      assert Tokens.font("--font-mono") =~ "monospace"
      refute Tokens.font("--font-display") =~ "\""
    end
  end

  describe "output that cannot read CSS variables" do
    test "notification emails are drawn in the Day tokens with the token fonts" do
      user = Tr.AccountsFixtures.user_fixture()
      {:ok, email} = Tr.PostTracker.Notifier.deliver_new_comment_notification(user, "hi", "/x")

      for token <- ~w(--color-paper --color-ink --color-accent --color-accent-ink --color-rule) do
        assert email.html_body =~ Tokens.hex(:day, token), "the email never uses #{token}"
      end

      assert email.html_body =~ "font-family: #{Tokens.font("--font-body")}"
      refute email.html_body =~ "Courier"
      refute email.html_body =~ ~r/rgba?\(/
    end
  end
end
