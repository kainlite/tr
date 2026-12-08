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

  describe "short_title/1" do
    test "drops the series prefix before the first colon" do
      assert Company.short_title("Breaking and Defending Kubernetes: Attacking Your Own Cluster") ==
               "Attacking Your Own Cluster"
    end

    test "keeps a title without a colon" do
      assert Company.short_title("No colon here") == "No colon here"
    end

    test "only splits on the first colon" do
      assert Company.short_title("A: B: C") == "B: C"
    end

    test "keeps the whole title when nothing follows the separator" do
      assert Company.short_title("Trailing: ") == "Trailing: "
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

    test "depth has three proof posts" do
      depth = Enum.find(Company.principles("en"), &(&1.id == :depth))

      assert length(depth.posts) == 3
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
