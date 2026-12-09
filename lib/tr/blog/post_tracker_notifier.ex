defmodule Tr.PostTracker.Notifier do
  @moduledoc """
    Email notifier for posts and comments
  """
  import Swoosh.Email

  use Phoenix.VerifiedRoutes, endpoint: TrWeb.Endpoint, router: TrWeb.Router

  alias Tr.Mailer

  @site "https://segfault.pw"

  # HTML-escapes untrusted values (comment bodies, URLs built from client-supplied
  # slugs) before they are interpolated into the email HTML.
  defp esc(value) do
    value
    |> Phoenix.HTML.html_escape()
    |> Phoenix.HTML.safe_to_string()
  end

  # Delivers the email using the application mailer.
  defp deliver(recipient, subject, body) do
    email =
      new()
      |> to(recipient)
      |> from({"segfault", "noreply@segfault.pw"})
      |> subject(subject)
      |> html_body(body)

    with {:ok, _metadata} <- Mailer.deliver(email) do
      {:ok, email}
    end
  end

  @doc """
  Deliver instructions to update a user email.
  """
  def deliver_new_post_notification(user, subject, body, url) do
    deliver(
      user.email,
      subject,
      email_html(
        user,
        "New Article on segfault.pw",
        "A new article has been published on <strong>segfault.pw</strong>:",
        Earmark.as_html!(body),
        "Read Full Article",
        url
      )
    )
  end

  def deliver_new_comment_notification(user, body, url) do
    deliver(
      user.email,
      "You have a new message in #{url}",
      email_html(
        user,
        "New comment on segfault.pw",
        "A new comment was just added to a post you are following:",
        esc(body),
        "Read comment",
        url
      )
    )
  end

  def deliver_new_reply_notification(user, body, url) do
    deliver(
      user.email,
      "You have a new reply in #{url}",
      email_html(
        user,
        "New reply on segfault.pw",
        "A new reply was just added to a comment you are following:",
        esc(body),
        "Read comment",
        url
      )
    )
  end

  # Email clients cannot read the site's CSS variables or load its web fonts, so the colours are
  # the Day palette's tokens and the faces the token fallback stacks, both taken from tokens.css when
  # this module compiles.
  @paper TrWeb.Tokens.hex(:day, "--color-paper")
  @paper_2 TrWeb.Tokens.hex(:day, "--color-paper-2")
  @paper_3 TrWeb.Tokens.hex(:day, "--color-paper-3")
  @rule TrWeb.Tokens.hex(:day, "--color-rule")
  @ink TrWeb.Tokens.hex(:day, "--color-ink")
  @ink_2 TrWeb.Tokens.hex(:day, "--color-ink-2")
  @ink_3 TrWeb.Tokens.hex(:day, "--color-ink-3")
  @accent TrWeb.Tokens.hex(:day, "--color-accent")
  @accent_ink TrWeb.Tokens.hex(:day, "--color-accent-ink")
  @font_display TrWeb.Tokens.font("--font-display")
  @font_body TrWeb.Tokens.font("--font-body")
  @font_mono TrWeb.Tokens.font("--font-mono")

  # `intro` is trusted markup; `preview` must already be escaped or rendered by the caller.
  defp email_html(user, title, intro, preview, cta, url) do
    """
    <!DOCTYPE html>
    <html>
    <head>
      <meta charset="UTF-8">
      <meta name="viewport" content="width=device-width, initial-scale=1.0">
      <title>#{title}</title>
    </head>
    <body style="font-family: #{@font_body}; line-height: 1.6; color: #{@ink}; max-width: 600px; margin: 0 auto; padding: 20px; background-color: #{@paper_2};">
      <div style="background-color: #{@paper}; border: 1px solid #{@rule}; border-radius: 12px; padding: 24px;">
        <!-- Header -->
        <div style="border-bottom: 1px solid #{@rule}; padding-bottom: 15px; margin-bottom: 20px;">
          <a href="#{@site}" style="font-family: #{@font_display}; font-size: 28px; font-weight: 400; color: #{@ink}; text-decoration: none;">segfault.pw</a>
          <div style="display: block; margin-bottom: 5px; font-family: #{@font_mono}; font-size: 13px; color: #{@ink_3};">
            <span style="color: #{@accent};">$ </span>cat new_article.md
          </div>
        </div>

        <p>Hello #{esc(user.email)},</p>

        <p>#{intro}</p>

        <div style="background-color: #{@paper_2}; border-left: 2px solid #{@accent}; padding: 15px; margin: 20px 0; color: #{@ink_2};">
          #{preview}
        </div>

        <!-- CTA Button -->
        <table cellpadding="0" cellspacing="0" border="0">
          <tr>
            <td align="left" style="padding: 15px 0;">
              <a href="#{esc(url)}" style="background-color: #{@accent}; color: #{@accent_ink}; padding: 10px 20px; text-decoration: none; border-radius: 999px; font-weight: 600; display: inline-block;">#{cta}</a>
            </td>
          </tr>
        </table>

        <!-- Footer -->
        <div style="margin-top: 30px; font-size: 12px; color: #{@ink_3}; text-align: center; border-top: 1px solid #{@rule}; padding-top: 15px;">
          <p>You're receiving this because you subscribed to updates from segfault.pw</p>
          <p>You can <a href="#{@site}#{~p"/users/settings"}" style="color: #{@ink_2}; text-decoration: underline;">unsubscribe</a> at any time from your settings page.</p>
          <p>&copy; segfault.pw | <span style="font-family: #{@font_mono}; background-color: #{@paper_3}; color: #{@ink_2}; padding: 2px 4px; border-radius: 3px;">root@segfault:~#</span></p>
        </div>
      </div>
    </body>
    </html>
    """
  end
end
