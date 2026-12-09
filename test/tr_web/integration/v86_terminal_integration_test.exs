defmodule TrWeb.Integration.V86TerminalIntegrationTest do
  @moduledoc """
  The real-Linux terminal's keyboard handling, driven in the browser. The Linux VM itself (libv86,
  its wasm and a kernel image) is not part of the build, so a stand-in emulator records what the
  terminal sends to the guest's serial port; everything else is the real runner bundle.
  """
  use TrWeb.FeatureCase, async: false
  use Wallaby.Feature

  import Wallaby.Query

  alias Wallaby.Browser

  @fake_v86 """
  window.__sent = [];
  window.V86 = function () {
    var self = this;
    this.listeners = {};
    setTimeout(function () {
      var out = "Welcome to the stand-in\\r\\n~# ";
      for (var i = 0; i < out.length; i++) {
        (self.listeners["serial0-output-byte"] || []).forEach(function (f) { f(out.charCodeAt(i)); });
      }
    }, 100);
  };
  window.V86.prototype.add_listener = function (name, f) {
    (this.listeners[name] = this.listeners[name] || []).push(f);
  };
  window.V86.prototype.serial0_send = function (data) { window.__sent.push(data); };
  window.V86.prototype.restart = function () {};

  var el = document.createElement("div");
  el.id = "v86-test";
  document.body.appendChild(el);
  var s = document.createElement("script");
  s.src = "/assets/v86-runner.js";
  s.onload = function () {
    window.TrV86.mount(el, {
      id: "stand-in",
      title: "Stand-in VM",
      instruction: "Type into the terminal.",
      verify: { command: "true", expect: "never" }
    });
  };
  document.head.appendChild(s);
  return true;
  """

  defp run_js(session, script) do
    Browser.execute_script(session, script, fn value -> send(self(), {:script, value}) end)

    receive do
      {:script, value} -> value
    after
      5_000 -> flunk("execute_script returned nothing for: #{script}")
    end
  end

  defp sent(session), do: run_js(session, "return window.__sent.join('');")

  defp active?(session),
    do:
      run_js(
        session,
        "return document.getElementById('v86-test').classList.contains('tr-v86-active');"
      )

  defp boot(session) do
    session = visit(session, "/en/about")
    run_js(session, @fake_v86)

    session
    |> click(css("#v86-test [data-role=start]"))
    |> assert_has(css("#v86-test .tr-v86-overlay-ready[role=button]"))
  end

  defp take_keyboard(session) do
    session = click(session, css("#v86-test .tr-v86-overlay"))
    assert_has(session, css("#v86-test.tr-v86-active"))

    assert eventually(session, "return !!document.activeElement.closest('#v86-test .xterm');"),
           "taking the keyboard did not focus the terminal: " <>
             run_js(session, "return document.activeElement.outerHTML.slice(0, 160);")

    run_js(session, "window.__sent = []; return true;")
    session
  end

  defp eventually(session, script, tries \\ 20) do
    cond do
      run_js(session, script) == true ->
        true

      tries <= 1 ->
        false

      true ->
        Process.sleep(100)
        eventually(session, script, tries - 1)
    end
  end

  test "one Escape reaches the guest and keeps the keyboard, so Esc :wq Enter arrives whole", %{
    session: session
  } do
    session = session |> boot() |> take_keyboard()

    send_keys(session, ["iDONE", :escape])
    Process.sleep(300)

    assert active?(session), "a single Escape released the terminal"
    assert sent(session) == "iDONE\e"

    send_keys(session, [":wq", :enter])
    Process.sleep(300)

    assert active?(session)
    assert sent(session) == "iDONE\e:wq\r"
  end

  test "two Escapes in quick succession release it; only the first reaches the guest", %{
    session: session
  } do
    session = session |> boot() |> take_keyboard()

    send_keys(session, [:escape, :escape])

    # The release runs once xterm is done with the key, a task after it, and refute_has does not
    # wait, so poll for it.
    assert eventually(
             session,
             "return !document.getElementById('v86-test').classList.contains('tr-v86-active');"
           ),
           "two Escapes did not release the terminal"

    assert_has(session, css("#v86-test .tr-v86-overlay-ready"))

    assert sent(session) == "\e"

    assert run_js(
             session,
             "return document.activeElement.classList.contains('tr-v86-overlay');"
           ),
           "focus did not return to the control that takes the keyboard"

    # Released, Tab moves on through the page instead of typing into the guest.
    send_keys(session, [:tab])
    Process.sleep(200)

    refute run_js(session, "return !!document.activeElement.closest('.xterm');")
    refute run_js(session, "return document.activeElement.classList.contains('tr-v86-overlay');")
    assert sent(session) == "\e"

    # Enter on the focused control gives the keyboard back.
    run_js(session, "document.querySelector('#v86-test .tr-v86-overlay').focus(); return true;")
    send_keys(session, [:enter])
    assert_has(session, css("#v86-test.tr-v86-active"))
  end

  test "Escapes further apart than the window each reach the guest", %{session: session} do
    session = session |> boot() |> take_keyboard()

    send_keys(session, [:escape])
    Process.sleep(900)
    send_keys(session, [:escape])
    Process.sleep(300)

    assert active?(session)
    assert sent(session) == "\e\e"
  end

  # textContent, not the rendered text: the stylesheet sets these in upper or lower case.
  defp text_of(session, selector),
    do: run_js(session, "return document.querySelector(#{Jason.encode!(selector)}).textContent;")

  test "the hint says how to leave, in the page's language", %{session: session} do
    session = boot(session)
    assert text_of(session, "#v86-test .tr-term-tip") =~ "Press Esc twice to leave the terminal"

    session = visit(session, "/es/about")
    run_js(session, @fake_v86)
    assert_has(session, css("#v86-test [data-role=start]"))

    assert text_of(session, "#v86-test .tr-term-tip") =~
             "Apretá Esc dos veces para salir de la terminal"

    assert text_of(session, "#v86-test [data-role=verify]") == "Verificar"
    assert text_of(session, "#v86-test [data-role=start]") =~ "Iniciá la máquina Linux"
  end
end
