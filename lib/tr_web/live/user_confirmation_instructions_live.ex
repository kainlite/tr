defmodule TrWeb.UserConfirmationInstructionsLive do
  use TrWeb, :live_view

  alias Tr.Accounts

  def render(assigns) do
    ~H"""
    <div class="lumen-page lumen-narrow">
      <header class="lumen-page-head">
        <h1 class="lumen-page-title">{gettext("No confirmation instructions received?")}</h1>
        <p class="lumen-page-lede">{gettext("We'll send a new confirmation link to your inbox")}</p>
      </header>

      <.simple_form
        for={@form}
        id="resend_confirmation_form"
        class="lumen-form"
        phx-submit="send_instructions"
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
            {gettext("Resend confirmation instructions")}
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

  def handle_event("send_instructions", %{"user" => %{"email" => email}}, socket) do
    if user = Accounts.get_user_by_email(email) do
      Accounts.deliver_user_confirmation_instructions(
        user,
        &url(~p"/users/confirm/#{&1}")
      )
    end

    info =
      gettext(
        "If your email is in our system and it has not been confirmed yet, you will receive an email with instructions shortly."
      )

    {:noreply,
     socket
     |> put_flash(:info, info)
     |> redirect(to: ~p"/")}
  end
end
