defmodule Tr.CompanyTest do
  use ExUnit.Case, async: false

  alias Tr.Company

  setup do
    Gettext.put_locale(TrWeb.Gettext, "en")
    :ok
  end

  describe "products/0" do
    test "includes sreagent and fretcade with their urls and images" do
      by_slug = Map.new(Company.products(), &{&1.slug, &1})

      assert by_slug["sreagent"].url == "https://www.sreagent.app"
      assert by_slug["sreagent"].image == "/images/sreagent-investigation.webp"
      assert by_slug["fretcade"].url == "https://fretcade.com"
      assert by_slug["fretcade"].image == "/images/fretcade-player.webp"
    end

    test "slugs are unique" do
      slugs = Enum.map(Company.products(), & &1.slug)

      refute Enum.empty?(slugs)
      assert slugs == Enum.uniq(slugs)
    end

    test "every product has every required key as a non-empty string" do
      keys = [:slug, :name, :audience, :description, :url, :cta, :image, :image_alt]

      refute Enum.empty?(Company.products())

      for product <- Company.products(), key <- keys do
        value = Map.fetch!(product, key)
        assert is_binary(value) and value != "", "#{product.slug}.#{key} is empty"
      end
    end

    test "every product declares positive integer screenshot dimensions" do
      for product <- Company.products(), key <- [:image_width, :image_height] do
        value = Map.fetch!(product, key)
        assert is_integer(value) and value > 0, "#{product.slug}.#{key} is not a positive integer"
      end
    end

    test "uses the spec copy in English" do
      by_slug = Map.new(Company.products(), &{&1.slug, &1})
      sreagent = by_slug["sreagent"]
      fretcade = by_slug["fretcade"]

      assert sreagent.audience == "For on-call and platform teams"
      assert sreagent.cta == "Visit sreagent.app"

      assert sreagent.description ==
               "AI-assisted incident investigation. When an alert fires, sreagent analyses it against your existing observability stack and delivers a root cause with supporting evidence."

      assert sreagent.image_alt ==
               "sreagent investigation page showing a summary and root cause for a failing checkout service"

      assert fretcade.audience == "For guitarists"
      assert fretcade.cta == "Visit fretcade.com"

      assert fretcade.description ==
               "Structured daily guitar practice. fretcade listens through your microphone, scores your playing, and adapts the routine to your progress."

      assert fretcade.image_alt ==
               "fretcade song player showing playback controls and guitar notation with tablature"
    end

    test "every translatable product string differs in Spanish" do
      english = Company.products()
      Gettext.put_locale(TrWeb.Gettext, "es")
      spanish = Company.products()

      for {en, es} <- Enum.zip(english, spanish),
          key <- [:audience, :description, :cta, :image_alt] do
        assert Map.fetch!(es, key) != Map.fetch!(en, key),
               "#{en.slug}.#{key} is not translated to Spanish"
      end

      for {en, es} <- Enum.zip(english, spanish), key <- [:slug, :name, :url, :image] do
        assert Map.fetch!(es, key) == Map.fetch!(en, key)
      end
    end

    test "each screenshot file exists and has the declared pixel dimensions" do
      for product <- Company.products() do
        path = Path.join("priv/static", product.image)

        assert File.exists?(path), "#{path} is missing"
        assert webp_dimensions(File.read!(path)) == {product.image_width, product.image_height}
      end
    end
  end

  describe "testimonials/0" do
    test "is empty until a real testimonial exists" do
      assert Company.testimonials() == []
    end
  end

  describe "short_title/2" do
    test "drops a series prefix before the first colon" do
      assert Company.short_title(
               "Breaking and Defending Kubernetes: Attacking Your Own Cluster",
               Tr.Blog.series_prefixes("en")
             ) == "Attacking Your Own Cluster"
    end

    test "keeps the whole title when the text before the colon is not a series" do
      title = "Kubernetes RBAC deep dive: Understanding authorization with kubectl and curl"

      assert Company.short_title(title, Tr.Blog.series_prefixes("en")) == title
      assert Company.short_title("A: B", []) == "A: B"
    end

    test "keeps a title without a colon" do
      assert Company.short_title("No colon here", ["No colon here"]) == "No colon here"
    end

    test "only splits on the first colon" do
      assert Company.short_title("A: B: C", ["A"]) == "B: C"
      assert Company.short_title("A: B: C", ["A: B"]) == "A: B: C"
    end

    test "keeps the whole title when nothing follows the separator" do
      assert Company.short_title("Trailing: ", ["Trailing"]) == "Trailing: "
    end
  end

  describe "Tr.Blog.series_prefixes/1" do
    test "lists a prefix only when two or more posts in that language share it" do
      for locale <- ["en", "es"] do
        series = Tr.Blog.series_prefixes(locale)
        assert series != []

        # Every series has at least its first, already released, part in the language.
        for prefix <- series do
          assert Enum.any?(Tr.Blog.posts(locale), &String.starts_with?(&1.title, prefix <> ": ")),
                 "#{prefix} names no #{locale} post"
        end
      end

      assert "Breaking and Defending Kubernetes" in Tr.Blog.series_prefixes("en")
      assert "Rompiendo y Defendiendo Kubernetes" in Tr.Blog.series_prefixes("es")
      assert "DevOps from Zero to Hero" in Tr.Blog.series_prefixes("en")
      refute "Kubernetes RBAC deep dive" in Tr.Blog.series_prefixes("en")
      refute "Kubernetes RBAC a fondo" in Tr.Blog.series_prefixes("es")
      refute "Breaking and Defending Kubernetes" in Tr.Blog.series_prefixes("es")
    end
  end

  describe "proof_posts/2" do
    test "resolves existing ids, skips unknown ones and strips the series prefix" do
      assert [post] =
               Company.proof_posts("en", [
                 "devops-from-zero-to-hero-observability",
                 "does-not-exist"
               ])

      assert post.path == "/en/blog/devops-from-zero-to-hero-observability"
      refute String.starts_with?(post.title, "DevOps from Zero to Hero")
      assert post.title != ""
    end

    test "returns an empty list for no ids" do
      assert Company.proof_posts("en", []) == []
    end

    test "keeps the order of the given ids" do
      ids = [
        "devops-from-zero-to-hero-incident-response",
        "devops-from-zero-to-hero-security-hardening",
        "devops-from-zero-to-hero-observability"
      ]

      assert Enum.map(Company.proof_posts("en", ids), & &1.path) ==
               Enum.map(ids, &"/en/blog/#{&1}")
    end

    test "shortens a series title and keeps a one-off title whole" do
      assert [series, one_off] =
               Company.proof_posts("en", [
                 "breaking-and-defending-kubernetes-attacking-your-own-cluster",
                 "rbac-deep-dive"
               ])

      assert series.title == "Attacking Your Own Cluster"

      assert one_off.title ==
               "Kubernetes RBAC deep dive: Understanding authorization with kubectl and curl"

      assert [es_series] =
               Company.proof_posts("es", [
                 "breaking-and-defending-kubernetes-attacking-your-own-cluster"
               ])

      assert es_series.title == "Atacando tu Propio Cluster"
    end

    test "uses the post in the requested language" do
      [post] = Company.proof_posts("es", ["devops-from-zero-to-hero-observability"])

      assert post.path == "/es/blog/devops-from-zero-to-hero-observability"
      assert post.title == "Observabilidad en Kubernetes"
    end
  end

  describe "principles/1" do
    test "returns the security and depth principles in order" do
      principles = Company.principles("en")

      assert Enum.map(principles, & &1.id) == [:security, :depth]
      assert Enum.map(principles, & &1.title) == ["Security first.", "Understood in depth."]
      assert Enum.all?(principles, &(is_binary(&1.body) and &1.body != ""))
    end

    test "the configured ids are the security and depth lists, in order" do
      assert Company.proof_post_ids(:security) == [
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

      assert Company.proof_post_ids(:depth) == [
               "devops-from-zero-to-hero-incident-response",
               "devops-from-zero-to-hero-observability",
               "devops-from-zero-to-hero-the-complete-pipeline",
               "devops-from-zero-to-hero-kubernetes-fundamentals"
             ]
    end

    test "every configured id has a post file" do
      for principle <- [:security, :depth], id <- Company.proof_post_ids(principle) do
        assert [_ | _] = Path.wildcard("priv/posts/*/*-#{id}.md"), "no post file for #{id}"
      end
    end

    test "depth links its four posts in order" do
      depth = Enum.find(Company.principles("en"), &(&1.id == :depth))

      assert Enum.map(depth.posts, & &1.path) ==
               Enum.map(Company.proof_post_ids(:depth), &"/en/blog/#{&1}")
    end

    test "security lists the resolving posts in the configured order, at most eight" do
      security = Enum.find(Company.principles("en"), &(&1.id == :security))
      published = MapSet.new(Tr.Blog.posts("en"), & &1.id)

      expected =
        :security
        |> Company.proof_post_ids()
        |> Enum.filter(&MapSet.member?(published, &1))
        |> Enum.take(8)

      assert Company.max_proof_posts() == 8
      assert length(security.posts) <= 8
      assert Enum.map(security.posts, & &1.path) == Enum.map(expected, &"/en/blog/#{&1}")
    end

    test "proof_posts/3 keeps at most the limit, from the front" do
      ids = Company.proof_post_ids(:security) ++ Company.proof_post_ids(:depth)
      all = Company.proof_posts("en", ids)

      assert length(all) > 8
      assert Company.proof_posts("en", ids, 8) == Enum.take(all, 8)
      assert Company.proof_posts("en", ids, 0) == []
    end

    test "no post appears in both lists" do
      security = Company.proof_post_ids(:security)
      depth = Company.proof_post_ids(:depth)

      assert MapSet.disjoint?(MapSet.new(security), MapSet.new(depth))

      for locale <- ["en", "es"] do
        [security, depth] = Company.principles(locale)
        paths = Enum.map(security.posts ++ depth.posts, & &1.path)

        assert paths == Enum.uniq(paths)
      end
    end

    test "each principle links to all of its posts" do
      [security, depth] = Company.principles("en")

      assert security.more == %{label: "All security posts", path: "/en/blog/tags/security"}
      assert depth.more == %{label: "All posts", path: "/en/blog"}
    end

    test "the links to all posts are localised" do
      Gettext.put_locale(TrWeb.Gettext, "es")
      [security, depth] = Company.principles("es")

      assert security.more == %{
               label: "Todos los artículos de seguridad",
               path: "/es/blog/tags/security"
             }

      assert depth.more == %{label: "Todos los artículos", path: "/es/blog"}
    end

    test "principle copy is the spec copy in English" do
      [security, depth] = Company.principles("en")

      assert security.body ==
               "We test our own infrastructure the way an attacker would, and publish what we learn so others can defend against it."

      assert depth.body ==
               "We have published detailed, hands-on engineering material since 2018, and we only run systems in production that we can explain end to end."
    end

    test "titles and bodies differ in Spanish" do
      english = Company.principles("en")
      Gettext.put_locale(TrWeb.Gettext, "es")
      spanish = Company.principles("es")

      assert Enum.map(spanish, & &1.id) == Enum.map(english, & &1.id)

      for {en, es} <- Enum.zip(english, spanish) do
        assert es.title != en.title
        assert es.body != en.body
      end

      assert Enum.map(spanish, & &1.title) == [
               "La seguridad primero.",
               "Entendido en profundidad."
             ]
    end

    test "security posts resolve to English paths and start with the first article" do
      security = Enum.find(Company.principles("en"), &(&1.id == :security))

      assert [first | _] = security.posts
      assert first.path == "/en/blog/breaking-and-defending-kubernetes-attacking-your-own-cluster"
      assert Enum.all?(security.posts, &String.starts_with?(&1.path, "/en/blog/"))
    end

    test "spanish post paths use the es prefix" do
      for principle <- Company.principles("es"), post <- principle.posts do
        assert String.starts_with?(post.path, "/es/blog/")
      end
    end
  end

  defp webp_dimensions(<<"RIFF", _size::binary-size(4), "WEBP", chunk::binary>>) do
    case chunk do
      <<"VP8X", _len::binary-size(4), _flags::binary-size(4), w::little-24, h::little-24,
        _::binary>> ->
        {w + 1, h + 1}

      <<"VP8L", _len::binary-size(4), 0x2F, bits::little-32, _::binary>> ->
        {Bitwise.band(bits, 0x3FFF) + 1, Bitwise.band(Bitwise.bsr(bits, 14), 0x3FFF) + 1}

      <<"VP8 ", _len::binary-size(4), _tag::binary-size(3), 0x9D, 0x01, 0x2A, w::little-16,
        h::little-16, _::binary>> ->
        {Bitwise.band(w, 0x3FFF), Bitwise.band(h, 0x3FFF)}
    end
  end
end
