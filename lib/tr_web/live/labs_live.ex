defmodule TrWeb.LabsLive do
  use TrWeb, :live_view

  alias Tr.Labs

  @impl true
  def mount(_params, _session, socket) do
    locale = Gettext.get_locale(TrWeb.Gettext)

    {
      :ok,
      socket
      |> assign(:page_title, "SegFault - Interactive Labs")
      |> assign(:og_url, TrWeb.Endpoint.url() <> "/#{locale}/labs")
      |> assign(:og_hreflang_en, TrWeb.Endpoint.url() <> "/en/labs")
      |> assign(:og_hreflang_es, TrWeb.Endpoint.url() <> "/es/labs")
      |> assign(:locale, locale)
      |> assign(:tracks, Labs.tracks())
      |> assign(:by_post, Labs.by_post())
      |> assign(:count, Labs.count())
      |> assign(:section, :labs)
    }
  end

  defp lab_href(locale, lab), do: "/#{locale}/blog/#{lab.post_id}##{lab.div_id}"

  defp mode_label(%{mode: "v86"}), do: gettext("real VM")
  defp mode_label(_), do: gettext("drill")

  @impl true
  def render(assigns) do
    ~H"""
    <div id="labs-root" phx-hook="LabProgress" class="lumen-page">
      <header class="lumen-page-head">
        <h1 class="lumen-page-title">{gettext("Interactive Labs")}</h1>
        <p class="lumen-page-lede">
          {gettext(
            "Hands-on challenges you finish right here in your browser. No signup, no servers: scripted command drills plus real Linux boxes compiled to WebAssembly. Pick a track, or jump straight into any lab."
          )}
        </p>
        <div class="lumen-labs__progress">
          <span class="lumen-meta">{gettext("progress")}</span>
          <span class="lumen-meter" aria-hidden="true">
            <span data-labs-bar style="width:0%"></span>
          </span>
          <span class="lumen-meta">
            <span data-labs-done>0</span> / <span data-labs-total>{@count}</span>
          </span>
        </div>
      </header>

      <nav class="lumen-labs__index" aria-label={gettext("Jump to a track")} data-toc="tracks">
        <ul>
          <li :for={track <- @tracks}>
            <a href={"#track-#{track.slug}"} data-index-track={track.slug}>
              <span class="lumen-labs__index-icon" aria-hidden="true">{track.icon}</span>
              <span class="lumen-labs__index-title">{track.title}</span>
              <span class="lumen-meta" data-track-count>0 / {length(track.labs)}</span>
            </a>
          </li>
        </ul>
      </nav>

      <section class="lumen-card lumen-streak" data-streak hidden>
        <dl class="lumen-streak__stats">
          <div>
            <dt class="lumen-meta">🔥 {gettext("day streak")}</dt>
            <dd data-streak-current>0</dd>
          </div>
          <div>
            <dt class="lumen-meta">{gettext("longest")}</dt>
            <dd data-streak-longest>0</dd>
          </div>
          <div>
            <dt class="lumen-meta">{gettext("solved")}</dt>
            <dd data-streak-total>0</dd>
          </div>
        </dl>
        <div class="lumen-heatmap" data-heatmap aria-hidden="true"></div>
      </section>

      <section class="lumen-labs__section" aria-labelledby="labs-tracks-title">
        <h2 id="labs-tracks-title" class="lumen-section-title">{gettext("Tracks")}</h2>
        <div class="lumen-labs__tracks">
          <section
            :for={track <- @tracks}
            id={"track-#{track.slug}"}
            data-track={track.slug}
            class="lumen-card lumen-track"
            aria-labelledby={"track-#{track.slug}-title"}
          >
            <div class="lumen-track__head">
              <span class="lumen-track__icon" aria-hidden="true">{track.icon}</span>
              <h3 id={"track-#{track.slug}-title"} class="lumen-track__title">{track.title}</h3>
              <span class="lumen-meta" data-track-count>0 / {length(track.labs)}</span>
            </div>
            <span class="lumen-meter" aria-hidden="true">
              <span data-track-bar style="width:0%"></span>
            </span>
            <p class="lumen-track__desc">{track.desc}</p>
            <ol class="lumen-track__labs">
              <li :for={{lab, i} <- Enum.with_index(track.labs, 1)}>
                <.link href={lab_href(@locale, lab)} data-lab-id={lab.id} class="lumen-lab">
                  <span data-lab-check class="lumen-lab__check"></span>
                  <span class="lumen-lab__n">{i}.</span>
                  <span class="lumen-lab__title">{lab.title}</span>
                  <span class="lumen-meta">{mode_label(lab)}</span>
                </.link>
              </li>
            </ol>
            <div class="lumen-track__rewards" data-track-rewards hidden>
              <p class="lumen-track__done">✓ {gettext("Track complete!")}</p>
              <div class="lumen-actions">
                <button
                  type="button"
                  class="lumen-btn lumen-btn--quiet"
                  data-cert
                  data-track-title={track.title}
                >
                  🎓 {gettext("Certificate")}
                </button>
                <button
                  type="button"
                  class="lumen-btn lumen-btn--quiet"
                  data-copy-badge
                  data-track-slug={track.slug}
                  data-track-title={track.title}
                >
                  🔗 {gettext("Copy badge")}
                </button>
              </div>
            </div>
          </section>
        </div>
      </section>

      <section class="lumen-labs__section" aria-labelledby="labs-posts-title">
        <h2 id="labs-posts-title" class="lumen-section-title">{gettext("Posts with labs")}</h2>
        <ul class="lumen-labs__posts">
          <li :for={group <- @by_post}>
            <.link navigate={~p"/#{@locale}/blog/#{group.post_id}"}>{group.post_title}</.link>
            <span class="lumen-meta">
              {length(group.labs)} {if length(group.labs) > 1,
                do: gettext("labs"),
                else: gettext("lab")}
            </span>
          </li>
        </ul>
      </section>
    </div>
    """
  end
end
