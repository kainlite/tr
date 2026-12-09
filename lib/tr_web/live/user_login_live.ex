defmodule TrWeb.UserLoginLive do
  use TrWeb, :live_view

  def render(assigns) do
    ~H"""
    <div class="lumen-page lumen-narrow">
      <header class="lumen-page-head">
        <h1 class="lumen-page-title">{gettext("Sign in to account")}</h1>
        <p class="lumen-page-lede">
          {gettext("Don't have an account?")}
          <.link navigate={~p"/users/register"}>{gettext("Sign up")}</.link>
          {gettext("for an account now.")}
        </p>
      </header>

      <TrWeb.OAuthComponent.buttons
        oauth_google_url={@oauth_google_url}
        oauth_github_url={@oauth_github_url}
      />

      <.simple_form
        for={@form}
        id="login_form"
        class="lumen-form"
        action={~p"/users/log_in"}
        phx-update="ignore"
      >
        <.input field={@form[:email]} type="email" label={gettext("Email")} required />
        <.input field={@form[:password]} type="password" label={gettext("Password")} required />

        <:actions>
          <.input field={@form[:remember_me]} type="checkbox" label={gettext("Keep me logged in")} />
          <.link href={~p"/users/reset_password"} class="lumen-link">
            {gettext("Forgot your password?")}
          </.link>
        </:actions>
        <:actions>
          <.button phx-disable-with={gettext("Signing in...")} class="w-full">
            {gettext("Sign in")} <span aria-hidden="true">→</span>
          </.button>
        </:actions>
      </.simple_form>
    </div>
    """
  end

  def mount(_params, _session, socket) do
    email = Phoenix.Flash.get(socket.assigns.flash, :email)
    form = to_form(%{"email" => email}, as: "user")

    socket =
      socket
      |> assign(form: form)
      |> assign(:oauth_google_url, ~p"/auth/google")
      |> assign(:oauth_github_url, ~p"/auth/github")

    {:ok, socket, temporary_assigns: [form: form]}
  end
end
