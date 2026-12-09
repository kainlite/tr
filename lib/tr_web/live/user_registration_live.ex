defmodule TrWeb.UserRegistrationLive do
  use TrWeb, :live_view

  alias Tr.Accounts
  alias Tr.Accounts.User

  def render(assigns) do
    ~H"""
    <div class="lumen-page lumen-narrow">
      <header class="lumen-page-head">
        <h1 class="lumen-page-title">{gettext("Register for an account")}</h1>
        <p class="lumen-page-lede">
          {gettext("Already registered?")}
          <.link navigate={log_in_path()}>{pgettext("registration lede", "Sign in")}</.link>
          {gettext("to your account now.")}
        </p>
      </header>

      <TrWeb.OAuthComponent.buttons
        oauth_google_url={@oauth_google_url}
        oauth_github_url={@oauth_github_url}
      />

      <.simple_form
        for={@form}
        id="registration_form"
        class="lumen-form"
        phx-submit="save"
        phx-change="validate"
        phx-trigger-action={@trigger_submit}
        action={~p"/#{Gettext.get_locale(TrWeb.Gettext)}/users/log_in?_action=registered"}
        method="post"
      >
        <.error :if={@check_errors}>
          {gettext("Oops, something went wrong! Please check the errors below.")}
        </.error>

        <.input
          field={@form[:display_name]}
          type="text"
          label={gettext("Superhero name (Used for comments)")}
          value={@display_name}
          required
        />
        <.input field={@form[:email]} type="email" label={gettext("Email")} required />
        <.input field={@form[:password]} type="password" label={gettext("Password")} required />

        <:actions>
          <.button phx-disable-with={gettext("Creating account...")} class="w-full">
            {gettext("Create an account")}
          </.button>
        </:actions>
      </.simple_form>
    </div>
    """
  end

  def mount(_params, _session, socket) do
    changeset = Accounts.change_user_registration(%User{})

    socket =
      socket
      |> assign(trigger_submit: false, check_errors: false)
      |> assign_new(:display_name, fn -> get_display_name() end)
      |> assign(:oauth_google_url, ~p"/auth/google")
      |> assign(:oauth_github_url, ~p"/auth/github")
      |> assign_form(changeset)

    {:ok, socket, temporary_assigns: [form: nil]}
  end

  def handle_event("save", %{"user" => user_params}, socket) do
    user_params = Map.put(user_params, "avatar_url", Tr.Faker.avatar_url())

    case Accounts.register_user(user_params) do
      {:ok, user} ->
        {:ok, _} =
          Accounts.deliver_user_confirmation_instructions(
            user,
            &url(~p"/users/confirm/#{&1}")
          )

        changeset = Accounts.change_user_registration(user)
        {:noreply, socket |> assign(trigger_submit: true) |> assign_form(changeset)}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, socket |> assign(check_errors: true) |> assign_form(changeset)}
    end
  end

  def handle_event("validate", %{"user" => user_params}, socket) do
    changeset = Accounts.change_user_registration(%User{}, user_params)
    {:noreply, assign_form(socket, Map.put(changeset, :action, :validate))}
  end

  defp assign_form(socket, %Ecto.Changeset{} = changeset) do
    form = to_form(changeset, as: "user")

    if changeset.valid? do
      assign(socket, form: form, check_errors: false)
    else
      assign(socket, form: form)
    end
  end

  defp log_in_path, do: ~p"/#{Gettext.get_locale(TrWeb.Gettext)}/users/log_in"

  defp get_display_name() do
    Tr.Faker.display_name()
  end
end
