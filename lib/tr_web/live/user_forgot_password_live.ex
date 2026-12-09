defmodule TrWeb.UserForgotPasswordLive do
  use TrWeb, :live_view

  alias Tr.Accounts

  def render(assigns) do
    ~H"""
    <div class="lumen-page lumen-narrow">
      <header class="lumen-page-head">
        <h1 class="lumen-page-title">{gettext("Forgot your password?")}</h1>
        <p class="lumen-page-lede">{gettext("We'll send a password reset link to your inbox")}</p>
      </header>

      <.simple_form
        for={@form}
        id="reset_password_form"
        class="lumen-form"
        phx-submit="send_email"
      >
        <.input
          field={@form[:email]}
          type="email"
          label={gettext("Email")}
          placeholder={gettext("Email")}
          required
        />
        <:actions>
          <.button phx-disable-with={gettext("Sending...")} class="w-full">
            {gettext("Send password reset instructions")}
          </.button>
        </:actions>
      </.simple_form>

      <p class="lumen-note">
        <.link href={~p"/users/register"}>{gettext("Register")}</.link>
        <.link href={~p"/users/log_in"}>{gettext("Log in")}</.link>
      </p>
    </div>
    """
  end

  def mount(_params, _session, socket) do
    {:ok, assign(socket, form: to_form(%{}, as: "user"))}
  end

  def handle_event("send_email", %{"user" => %{"email" => email}}, socket) do
    if user = Accounts.get_user_by_email(email) do
      Accounts.deliver_user_reset_password_instructions(
        user,
        &url(~p"/users/reset_password/#{&1}")
      )
    end

    info =
      gettext(
        "If your email is in our system, you will receive instructions to reset your password shortly."
      )

    {:noreply,
     socket
     |> put_flash(:info, info)
     |> redirect(to: ~p"/")}
  end
end
