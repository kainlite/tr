defmodule TrWeb.Gettext do
  @moduledoc """
  A module providing Internationalization with a gettext-based API.

  By using [Gettext](https://hexdocs.pm/gettext),
  your module gains a set of macros for translations, for example:

      import TrWeb.Gettext

      # Simple translation
      gettext("Here is the string to translate")

      # Plural translation
      ngettext("Here is the string to translate",
               "Here are the strings to translate",
               3)

      # Domain-based translation
      dgettext("errors", "Here is the error message to translate")

  See the [Gettext Docs](https://hexdocs.pm/gettext) for detailed usage.
  """
  use Gettext.Backend, otp_app: :tr

  # The plural lookups Gettext compiles from the translated errors.po call
  # Gettext.Plural.plural/2 with an %Expo.PluralForms{} built at compile time, which Dialyzer on
  # OTP 28 reports as an opaque-type mismatch in this generated code. Nothing in this module is
  # hand-written, so the opacity check is switched off here only.
  @dialyzer :no_opaque
end
