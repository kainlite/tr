defmodule Tr.Company do
  @moduledoc """
  Content for the company home page: products, testimonials and the blog
  posts that back each principle.

  Adding a product is a new map in `products/0`. A testimonial section is
  rendered only when `testimonials/0` returns at least one entry.
  """
  use Gettext, backend: TrWeb.Gettext

  # More ids than are shown: future-dated posts resolve only on their date, and
  # the list keeps the first @max_proof_posts that do.
  @security_post_ids [
    "breaking-and-defending-kubernetes-attacking-your-own-cluster",
    "breaking-and-defending-kubernetes-detecting-what-we-just-did",
    "breaking-and-defending-kubernetes-threat-modelling-atlantis",
    "devops-from-zero-to-hero-security-hardening",
    "sre-security-as-code",
    "sre-secrets-management-in-kubernetes",
    "rbac-deep-dive",
    "kubernetes_authentication_and_authorization",
    "kubernetes_image_policy_webhook_explained",
    "actually_using_vault_on_kubernetes"
  ]

  @depth_post_ids [
    "devops-from-zero-to-hero-incident-response",
    "devops-from-zero-to-hero-observability",
    "devops-from-zero-to-hero-the-complete-pipeline",
    "devops-from-zero-to-hero-kubernetes-fundamentals"
  ]

  @max_proof_posts 8

  @type product :: %{
          slug: String.t(),
          name: String.t(),
          audience: String.t(),
          description: String.t(),
          url: String.t(),
          cta: String.t(),
          image: String.t(),
          image_width: pos_integer(),
          image_height: pos_integer(),
          image_alt: String.t()
        }

  @type testimonial :: %{
          quote: String.t(),
          name: String.t(),
          role: String.t(),
          company: String.t(),
          product: String.t()
        }

  @type proof_post :: %{title: String.t(), path: String.t()}

  @type principle :: %{
          id: atom(),
          title: String.t(),
          body: String.t(),
          posts: [proof_post()],
          more: %{label: String.t(), path: String.t()}
        }

  @spec products() :: [product()]
  def products do
    [
      %{
        slug: "sreagent",
        name: "sreagent",
        audience: gettext("For on-call and platform teams"),
        description:
          gettext(
            "AI-assisted incident investigation. When an alert fires, sreagent analyses it against your existing observability stack and delivers a root cause with supporting evidence."
          ),
        url: "https://www.sreagent.app",
        cta: gettext("Visit sreagent.app"),
        image: "/images/sreagent-investigation.webp",
        image_width: 1600,
        image_height: 1000,
        image_alt:
          gettext(
            "sreagent investigation page showing a summary and root cause for a failing checkout service"
          )
      },
      %{
        slug: "fretcade",
        name: "fretcade",
        audience: gettext("For guitarists"),
        description:
          gettext(
            "Structured daily guitar practice. fretcade listens through your microphone, scores your playing, and adapts the routine to your progress."
          ),
        url: "https://fretcade.com",
        cta: gettext("Visit fretcade.com"),
        image: "/images/fretcade-player.webp",
        image_width: 876,
        image_height: 784,
        image_alt:
          gettext(
            "fretcade song player showing playback controls and guitar notation with tablature"
          )
      }
    ]
  end

  @spec testimonials() :: [testimonial()]
  def testimonials, do: []

  @spec principles(String.t()) :: [principle()]
  def principles(locale) do
    [
      %{
        id: :security,
        title: gettext("Security first."),
        body:
          gettext(
            "We test our own infrastructure the way an attacker would, and publish what we learn so others can defend against it."
          ),
        posts: proof_posts(locale, @security_post_ids, @max_proof_posts),
        more: %{label: gettext("All security posts"), path: "/#{locale}/blog/tags/security"}
      },
      %{
        id: :depth,
        title: gettext("Understood in depth."),
        body:
          gettext(
            "We have published detailed, hands-on engineering material since 2018, and we only run systems in production that we can explain end to end."
          ),
        posts: proof_posts(locale, @depth_post_ids, @max_proof_posts),
        more: %{label: gettext("All posts"), path: "/#{locale}/blog"}
      }
    ]
  end

  @doc "The most proof posts a principle lists."
  @spec max_proof_posts() :: pos_integer()
  def max_proof_posts, do: @max_proof_posts

  @doc "The configured post ids of a principle, in display order, before resolving."
  @spec proof_post_ids(:security | :depth) :: [String.t()]
  def proof_post_ids(:security), do: @security_post_ids
  def proof_post_ids(:depth), do: @depth_post_ids

  @doc """
  Like `proof_posts/2`, keeping at most `limit` of the posts that resolve.
  """
  @spec proof_posts(String.t(), [String.t()], non_neg_integer()) :: [proof_post()]
  def proof_posts(locale, ids, limit), do: Enum.take(proof_posts(locale, ids), limit)

  @doc """
  Resolves post ids to link data for `locale`, keeping the given order.
  Ids that do not resolve (unpublished, future-dated or removed) are skipped.
  """
  @spec proof_posts(String.t(), [String.t()]) :: [proof_post()]
  def proof_posts(locale, ids) do
    posts = Map.new(Tr.Blog.posts(locale), &{&1.id, &1})
    series = Tr.Blog.series_prefixes(locale)

    for id <- ids, post = posts[id] do
      %{title: short_title(post.title, series), path: "/#{locale}/blog/#{post.id}"}
    end
  end

  @doc """
  Removes a series prefix from a post title: everything up to and including
  the first `": "`, but only when the text before it is one of `series` (a
  prefix two or more posts share). Any other title, and a title with nothing
  after the separator, is returned whole.
  """
  @spec short_title(String.t(), [String.t()]) :: String.t()
  def short_title(title, series) do
    case String.split(title, ": ", parts: 2) do
      [prefix, rest] when rest != "" -> if prefix in series, do: rest, else: title
      _ -> title
    end
  end
end
