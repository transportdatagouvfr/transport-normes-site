defmodule SiteDeNormesTest do
  use ExUnit.Case, async: true

  import LazyHTML, only: [from_document: 1, query: 2, text: 1, attribute: 2]

  @moduletag :tmp_dir

  doctest SiteDeNormes

  @source %{
    id: "netex-fr",
    name: "NeTEx FR",
    url: "https://github.com/etalab/transport-profil-netex-fr",
    refs: ["refs/tags/v1.0"]
  }

  # Same layout as written by `mix site.fetch`
  setup %{tmp_dir: tmp_dir} do
    sources_dir = Path.join(tmp_dir, "sources")
    write!(sources_dir, "netex-fr/tags/v1.0/README.md", "# NeTEx")
    write!(sources_dir, "netex-fr/tags/v1.0/NeTEx/_index.md", "---\ntitle: NeTEx\n---\n")
    write!(sources_dir, "netex-fr/tags/v1.0/NeTEx/arrets/index.md", "# Arrêts\n![](media/a.png)")
    write!(sources_dir, "netex-fr/tags/v1.0/NeTEx/arrets/media/a.png", "PNG")
    write!(sources_dir, "netex-fr/tags/v1.0/changelog.md", "# Changelog")
    write!(sources_dir, "netex-fr/tags/v1.0/.git", "gitdir: /local/path")

    output_dir = Path.join(tmp_dir, "site")
    SiteDeNormes.build(output_dir, sources_dir, [@source])
    %{sources_dir: sources_dir, output_dir: output_dir}
  end

  test "build/3 renders each markdown file, and copies the other files next to it", ctx do
    page = read!(ctx.output_dir, "profils/netex-fr/v1.0/arrets/index.html")

    assert page |> query("h1") |> text() == "Arrêts"
    assert page |> query("img") |> attribute("src") == ["media/a.png"]

    assert File.exists?(Path.join(ctx.output_dir, "profils/netex-fr/v1.0/arrets/media/a.png"))

    refute File.exists?(Path.join(ctx.output_dir, "profils/netex-fr/v1.0/.git"))
  end

  test "build/3 publishes NeTEx/ at the root of the version, without its _index.md", ctx do
    refute File.exists?(Path.join(ctx.output_dir, "profils/netex-fr/v1.0/NeTEx"))
  end

  # File.ls! and not File.exists?, the file system of macOS being case-insensitive
  test "build/3 publishes the files with lowercase paths", ctx do
    write!(ctx.sources_dir, "netex-fr/tags/v1.0/exemples/AccesLibre/index.md", "# Accès")
    write!(ctx.sources_dir, "netex-fr/tags/v1.0/exemples/AccesLibre/Stop.xml", "<Stop/>")
    SiteDeNormes.build(ctx.output_dir, ctx.sources_dir, [@source])

    exemples = Path.join(ctx.output_dir, "profils/netex-fr/v1.0/exemples")
    assert File.ls!(exemples) == ["acceslibre"]

    assert exemples |> Path.join("acceslibre") |> File.ls!() |> Enum.sort() == [
             "index.html",
             "stop.xml"
           ]
  end

  test "build/3 writes each page as the index.html of a directory, linking to the home page",
       ctx do
    page = read!(ctx.output_dir, "profils/netex-fr/v1.0/changelog/index.html")

    assert page |> query("h1") |> text() == "Changelog"
    assert page |> query(~s(a[title^="Accueil"])) |> attribute("href") == ["../../../../"]
  end

  test "build/3 adds to each page a selector of the versions of its profile", ctx do
    source = %{@source | refs: ["refs/heads/v2.0-wip", "refs/tags/v1.0"]}
    write!(ctx.sources_dir, "netex-fr/heads/v2.0-wip/README.md", "# NeTEx")
    SiteDeNormes.build(ctx.output_dir, ctx.sources_dir, [source])

    page = read!(ctx.output_dir, "profils/netex-fr/v1.0/arrets/index.html")

    assert page |> query("button[aria-controls=version-menu]") |> text() |> String.trim() ==
             "NeTEx FR v1.0"

    assert page |> query("#version-menu a") |> attribute("href") == [
             "../../../../profils/netex-fr/v2.0-wip/",
             "../../../../profils/netex-fr/v1.0/"
           ]

    assert page |> query("#version-menu a[aria-current]") |> text() |> String.trim() == "v1.0"

    assert read!(ctx.output_dir, "index.html") |> query("#version-menu") |> Enum.empty?()
  end

  # ── version selector on profile extras pages ──────────────────────────────

  test "build/4 adds version selector to extras under profils/siri-fr/", ctx do
    source = %{
      @source
      | id: "siri-fr",
        name: "SIRI FR",
        url: "https://github.com/etalab/transport-profil-siri-fr"
    }

    write!(ctx.sources_dir, "siri-fr/tags/v1.0/README.md", "# SIRI")
    write!(ctx.sources_dir, "siri-fr/tags/v1.0/SIRI/_index.md", "---\ntitle: SIRI\n---")

    extras = %{
      id: "extras",
      url: "https://github.com/etalab/transport-normes-site-extras",
      ref: "refs/heads/main",
      pages: %{"profils/siri-fr/guide.md" => "siri-fr/guide"},
      unplaced: "content"
    }

    write!(ctx.sources_dir, "extras/heads/main/profils/siri-fr/guide.md", "# Guide")

    SiteDeNormes.build(ctx.output_dir, ctx.sources_dir, [source], extras)

    page = read!(ctx.output_dir, "siri-fr/guide/index.html")

    # Version selector is present
    assert page |> query("button[aria-controls=version-menu]") |> Enum.any?()
    # Button shows profile name only (no current version for extras under profils/)
    assert page |> query("button[aria-controls=version-menu]") |> text() |> String.trim() ==
             "SIRI FR"

    # Extras pages show the profile name but no current version (no version in URL)
    assert page |> query("#version-menu a") |> attribute("href") == [
             "../../profils/siri-fr/v1.0/"
           ]

    # No link is marked as current since extras are not tied to a version
    refute page |> query("#version-menu a[aria-current=\"true\"]") |> Enum.any?()
  end

  test "build/4 adds version selector with multiple versions to extras", ctx do
    source = %{
      @source
      | id: "siri-fr",
        name: "SIRI FR",
        url: "https://github.com/etalab/transport-profil-siri-fr",
        refs: ["refs/tags/v2.0", "refs/tags/v1.0"]
    }

    write!(ctx.sources_dir, "siri-fr/tags/v1.0/README.md", "# SIRI")
    write!(ctx.sources_dir, "siri-fr/tags/v1.0/SIRI/_index.md", "---\ntitle: SIRI\n---")
    write!(ctx.sources_dir, "siri-fr/tags/v2.0/README.md", "# SIRI v2")
    write!(ctx.sources_dir, "siri-fr/tags/v2.0/SIRI/_index.md", "---\ntitle: SIRI v2\n---")

    extras = %{
      id: "extras",
      url: "https://github.com/etalab/transport-normes-site-extras",
      ref: "refs/heads/main",
      pages: %{"profils/siri-fr/guide.md" => "siri-fr/guide"},
      unplaced: "content"
    }

    write!(ctx.sources_dir, "extras/heads/main/profils/siri-fr/guide.md", "# Guide")

    SiteDeNormes.build(ctx.output_dir, ctx.sources_dir, [source], extras)

    page = read!(ctx.output_dir, "siri-fr/guide/index.html")

    # Both versions appear in the menu
    assert page |> query("#version-menu a") |> attribute("href") == [
             "../../profils/siri-fr/v2.0/",
             "../../profils/siri-fr/v1.0/"
           ]

    # Button shows profile name only (no current version for extras under profils/)
    assert page |> query("button[aria-controls=version-menu]") |> text() |> String.trim() ==
             "SIRI FR"

    # No link is marked as current since extras are not tied to a version
    refute page |> query("#version-menu a[aria-current=\"true\"]") |> Enum.any?()
  end

  test "build/3 links each page to its source file on GitHub, on its tag or branch", ctx do
    source = %{@source | refs: ["refs/heads/v2.0-wip", "refs/tags/v1.0"]}
    write!(ctx.sources_dir, "netex-fr/heads/v2.0-wip/README.md", "# NeTEx")
    SiteDeNormes.build(ctx.output_dir, ctx.sources_dir, [source])

    page = read!(ctx.output_dir, "profils/netex-fr/v1.0/arrets/index.html")

    assert page |> query(~s(a[href*="github.com"])) |> attribute("href") == [
             "https://github.com/etalab/transport-profil-netex-fr/blob/v1.0/NeTEx/arrets/index.md"
           ]

    assert page |> query(".fr-breadcrumb__after") |> text() |> String.trim() ==
             "(source : NeTEx/arrets/index.md)"
  end

  test "build/3 adds to each page a breadcrumb: home, profile and version, page", ctx do
    links =
      read!(ctx.output_dir, "profils/netex-fr/v1.0/arrets/index.html")
      |> query(".fr-breadcrumb__link")

    assert Enum.map(links, &String.trim(text(&1))) == ["Accueil", "NeTEx FR v1.0", "Arrêts"]

    assert attribute(links, "href") == [
             "../../../../",
             "../../../../profils/netex-fr/v1.0/"
           ]

    assert links |> query("[aria-current=page]") |> text() |> String.trim() == "Arrêts"

    # Home page of the site
    for {path, labels} <- [
          {"index.html", []}
        ] do
      page = read!(ctx.output_dir, path)
      assert page |> query(".fr-breadcrumb__link") |> Enum.map(&String.trim(text(&1))) == labels
      assert page |> query(~s(a[href*="github.com"])) |> Enum.empty?()
    end
  end

  test "build/3 names a page in the breadcrumb by the title of its front matter, else its first h1, else its file",
       ctx do
    write!(ctx.sources_dir, "netex-fr/tags/v1.0/a.md", "---\ntitle: Titre\n---\n# Section")
    write!(ctx.sources_dir, "netex-fr/tags/v1.0/b.md", "## Not a title")
    SiteDeNormes.build(ctx.output_dir, ctx.sources_dir, [@source])

    for {page, title} <- [{"a", "Titre"}, {"b", "b.md"}, {"changelog", "Changelog"}] do
      assert read!(ctx.output_dir, "profils/netex-fr/v1.0/#{page}/index.html")
             |> query(".fr-breadcrumb__link[aria-current=page]")
             |> text()
             |> String.trim() == title

      # <title> follows the same priority: front matter > first h1 > filename
      assert read!(ctx.output_dir, "profils/netex-fr/v1.0/#{page}/index.html")
             |> query("title")
             |> text()
             |> String.trim() == title <> " - normes.transport.data.gouv.fr v2 (bêta)"
    end
  end

  test "build/4 places the listed extra pages, and lists the other ones under a-placer/", ctx do
    extras = %{
      id: "extras",
      url: "https://github.com/etalab/transport-normes-site-extras",
      ref: "refs/heads/v1.0-wip",
      pages: %{"content/gouvernance.md" => "gouvernance"},
      unplaced: "content"
    }

    write!(ctx.sources_dir, "extras/heads/v1.0-wip/README.md", "# Dépôt")

    write!(
      ctx.sources_dir,
      "extras/heads/v1.0-wip/content/gouvernance.md",
      "---\ntitle: Gouv\n---\n"
    )

    write!(ctx.sources_dir, "extras/heads/v1.0-wip/content/netex.md", "---\ntitle: NeTEx\n---\n")
    SiteDeNormes.build(ctx.output_dir, ctx.sources_dir, [@source], extras)

    page = read!(ctx.output_dir, "gouvernance/index.html")

    assert page |> query(".fr-breadcrumb__link") |> Enum.map(&String.trim(text(&1))) == [
             "Accueil",
             "Gouv"
           ]

    assert page |> query(".fr-breadcrumb__after a") |> attribute("href") ==
             [
               "https://github.com/etalab/transport-normes-site-extras/blob/v1.0-wip/content/gouvernance.md"
             ]

    assert page |> query(".version-menu") |> Enum.empty?()
    assert page |> query("main .fr-alert") |> text() =~ "Version bêta"

    page = read!(ctx.output_dir, "a-placer/netex/index.html")

    assert page |> query(".fr-breadcrumb__link") |> Enum.map(&String.trim(text(&1))) ==
             ["Accueil", "Pages à emplacement provisoire", "NeTEx"]

    for path <- ["a-placer/index.html", "a-placer/netex/index.html"] do
      page = read!(ctx.output_dir, path)

      assert page |> query("main .fr-alert") |> text() =~ "Version bêta"
    end

    refute File.exists?(Path.join(ctx.output_dir, "a-placer/gouvernance"))
    refute File.exists?(Path.join(ctx.output_dir, "a-placer/README"))
  end

  test "build/4 raises if an extra page has the URL of another page", ctx do
    write!(ctx.sources_dir, "extras/heads/v1.0-wip/content/netex.md", "# NeTEx")
    write!(ctx.sources_dir, "extras/heads/v1.0-wip/content/autre.md", "# Autre")

    for path <- ["profils/netex-fr/v1.0/changelog", "a-placer/autre"] do
      extras = %{
        id: "extras",
        url: "https://github.com/etalab/transport-normes-site-extras",
        ref: "refs/heads/v1.0-wip",
        pages: %{"content/netex.md" => path},
        unplaced: "content"
      }

      assert_raise RuntimeError, ~r/written twice/, fn ->
        SiteDeNormes.build(ctx.output_dir, ctx.sources_dir, [@source], extras)
      end
    end
  end

  test "build/3 raises if a version wasn't fetched", ctx do
    source = %{@source | refs: ["refs/tags/v2.0"]}

    assert_raise RuntimeError, ~r/run `mix site.fetch` first/, fn ->
      SiteDeNormes.build(ctx.output_dir, ctx.sources_dir, [source])
    end
  end

  # Beta: must not be indexed
  # ── strip_invisible_whitespace ───────────────────────────────────────────

  describe "strip_invisible_whitespace/1" do
    test "removes soft hyphens (U+00AD)" do
      input = "Classifi\u00ADcation"
      assert SiteDeNormes.strip_invisible_whitespace(input) == "Classification"
    end

    test "removes zero-width spaces (U+200B)" do
      input = "hello\u200Bworld"
      assert SiteDeNormes.strip_invisible_whitespace(input) == "helloworld"
    end

    test "removes both soft hyphens and zero-width spaces" do
      input = "Classifi\u00ADcation\u200Bcolumn"
      assert SiteDeNormes.strip_invisible_whitespace(input) == "Classificationcolumn"
    end

    test "leaves normal text unchanged" do
      input = "Classification column"
      assert SiteDeNormes.strip_invisible_whitespace(input) == input
    end

    test "handles empty string" do
      assert SiteDeNormes.strip_invisible_whitespace("") == ""
    end
  end

  test "build/3 prevents indexing", ctx do
    assert File.read!(Path.join(ctx.output_dir, "robots.txt")) == "User-agent: *\nDisallow: /\n"

    assert read!(ctx.output_dir, "index.html")
           |> query(~s(meta[name="robots"]))
           |> attribute("content") ==
             ["noindex, nofollow"]
  end

  defp read!(dir, path), do: dir |> Path.join(path) |> File.read!() |> from_document()

  defp write!(dir, path, content) do
    path = Path.join(dir, path)
    File.mkdir_p!(Path.dirname(path))
    File.write!(path, content)
  end
end
