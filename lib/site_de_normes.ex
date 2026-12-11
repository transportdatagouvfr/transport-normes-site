defmodule SiteDeNormes do
  @moduledoc """
  Static site generator. Writes plain files to an output directory.
  """

  alias SiteDeNormes.{FrontMatter, Layouts, PostProcessing.ToC, SnippetsLanguageInference}
  alias SiteDeNormes.Transforms.{BlockquoteToHighlight, Dsfr, Navigation, DropEmbeddedStylesheets}

  @doc """
  Renders each Markdown file of each version of `sources` (fetched in `sources_dir`
  by `mix site.fetch`) to an HTML page, plus the pages of the `extras` content (see
  `config/config.exs`), plus a home page listing them.
  """
  def build(output_dir, sources_dir, sources, extras \\ nil) do
    File.rm_rf!(output_dir)
    File.mkdir_p!(output_dir)

    sources = for source <- sources, do: build_source(source, sources_dir, output_dir)

    extras =
      if extras,
        do: build_extras(extras, sources, sources_dir, output_dir),
        else: %{placed: [], unplaced: []}

    write_home!(output_dir, sources, extras)
    write!(output_dir, "robots.txt", robots_txt())

    copy_assets!(output_dir, "https://cdn.jsdelivr.net/npm/@gouvfr/dsfr@1.15.3", [
      "dist/artwork/pictograms/document/document.svg",
      "dist/artwork/pictograms/digital/in-progress.svg",
      "dist/artwork/pictograms/digital/data-visualization.svg"
    ])
  end

  @doc ~s(Directory of `ref` of `source`, relative to the sources directory, e.g. "netex-fr/tags/v2.4.0".)
  def version_path(source, ref), do: Path.join(source.id, String.replace_prefix(ref, "refs/", ""))

  @doc """
  Path of `ref` of `source` in the site, with the git name of the tag or branch as is.

      iex> SiteDeNormes.site_path(%{id: "netex-fr"}, "refs/tags/v2.4.0")
      "profils/netex-fr/v2.4.0"
      iex> SiteDeNormes.site_path(%{id: "netex-fr"}, "refs/heads/v2.5-wip")
      "profils/netex-fr/v2.5-wip"
  """
  def site_path(source, ref), do: Path.join(profile_path(source), version_name(ref))

  defp profile_path(source), do: Path.join("profils", source.id)

  # Git name of the tag or branch, e.g. "v2.4.0" for "refs/tags/v2.4.0"
  defp version_name(ref), do: String.replace(ref, ~r{^refs/(tags|heads)/}, "")

  # For the version selector of each page, the page of the profile and the home page
  defp build_versions(source) do
    for ref <- source.refs, do: %{name: version_name(ref), path: site_path(source, ref)}
  end

  defp build_version_definition(source, versions, ref) do
    %{
      profile: source.name,
      profile_id: source.id,
      name: version_name(ref),
      path: site_path(source, ref),
      all: versions,
      # Files of the version on GitHub, on its tag or branch
      source_url: "#{source.url}/blob/#{version_name(ref)}"
    }
  end

  # Builds each version of `source`, plus its page listing them
  defp build_source(source, sources_dir, output_dir) do
    versions = build_versions(source)

    for ref <- source.refs do
      version = build_version_definition(source, versions, ref)

      version_dir = Path.join(sources_dir, version_path(source, ref))

      build_version(version_dir, output_dir, site_path(source, ref), version)
    end

    %{id: source.id, name: source.name, versions: versions}
  end

  # Renders the Markdown files of the version to `path` in the site, and copies the other
  # files (images, examples...) next to them, so that the links between them work as is
  defp build_version(version_dir, output_dir, path, version) do
    File.dir?(version_dir) || raise "#{version_dir} not found, run `mix site.fetch` first"

    files =
      for file <- list_files(version_dir), published = publish_path(file) do
        %{path: file, site_path: Path.join(path, published)}
      end

    {markdown, others} = Enum.split_with(files, &(Path.extname(&1.path) == ".md"))

    for file <- others do
      write!(output_dir, file.site_path, File.read!(Path.join(version_dir, file.path)))
    end

    # URLs known before rendering, for each page to list the pages of its version
    pages = for file <- markdown, do: Map.put(file, :href, page_dir(file.site_path) <> "/")

    for page <- pages do
      assigns = %{
        version: version,
        file: page.path,
        source_url: "#{version.source_url}/#{page.path}",
        parents: [{"Accueil", ""}, {"#{version.profile} #{version.name}", version.path <> "/"}],
        pages_title: "Pages du profil #{version.profile} #{version.name}",
        href: page.href,
        navigation: ["norms", version.profile_id]
      }

      build_page(
        Path.join(version_dir, page.path),
        output_dir,
        page.site_path,
        assigns
      )
    end
  end

  # Remaps a file of the repository to its path in the version: this path decides where the
  # file is written in the site, hence the URL of the pages (see page_dir/1). nil: not
  # published. The parts of the profiles (NeTEx/, SIRI/) are at the root of the version,
  # without their _index.md (Hugo section page, front matter only). In lowercase, for URLs
  # independent of the case of the repository
  defp publish_path("README.md"), do: nil
  defp publish_path("NeTEx/_index.md"), do: nil
  defp publish_path("SIRI/_index.md"), do: nil
  defp publish_path("NeTEx/" <> file), do: String.downcase(file)
  defp publish_path("SIRI/" <> file), do: String.downcase(file)
  defp publish_path(file), do: String.downcase(file)

  @unplaced_path "a-placer"
  @unplaced_title "Pages à emplacement provisoire"

  # Renders the pages of the extra content placed in the site, and the other ones under
  # `a-placer/`, listed together. Returns the links of the home page to both
  defp build_extras(extras, sources, sources_dir, output_dir) do
    dir = Path.join(sources_dir, version_path(extras, extras.ref))
    File.dir?(dir) || raise "#{dir} not found, run `mix site.fetch` first"
    source_url = "#{extras.url}/blob/#{version_name(extras.ref)}"

    placed =
      for {file, path} <- extras.pages do
        navigation = resolve_extras_navigation(path)
        # For extras under profils/<profile>/, build a version selector from the source path
        version =
          case file do
            "profils/" <> rest ->
              [profile | _] = String.split(rest, "/", parts: 2)
              version_selector(["norms", profile], sources)

            _ ->
              version_selector(navigation, sources)
          end

        assigns = %{
          file: file,
          source_url: "#{source_url}/#{file}",
          parents: [{"Accueil", ""}],
          beta: true,
          navigation: navigation
        }

        assigns =
          if version do
            Map.put(assigns, :version, version)
          else
            assigns
          end

        title = build_page(Path.join(dir, file), output_dir, path <> ".md", assigns)
        %{title: title, href: path <> "/"}
      end

    pages =
      for file <- list_files(Path.join(dir, extras.unplaced)),
          Path.extname(file) == ".md",
          path = Path.join(extras.unplaced, file),
          not Map.has_key?(extras.pages, path) do
        site_path = Path.join(@unplaced_path, file)
        %{path: path, site_path: site_path, href: page_dir(site_path) <> "/"}
      end

    unplaced =
      for page <- pages do
        assigns = %{
          file: page.path,
          source_url: "#{source_url}/#{page.path}",
          parents: [{"Accueil", ""}, {@unplaced_title, @unplaced_path <> "/"}],
          pages_title: @unplaced_title,
          beta: true,
          href: page.href
        }

        title = build_page(Path.join(dir, page.path), output_dir, page.site_path, assigns)
        %{title: title, href: page.href}
      end

    write!(
      output_dir,
      Path.join(@unplaced_path, "index.html"),
      Layouts.render_page(%{
        title: @unplaced_title,
        breadcrumb: [{"Accueil", "../"}, {@unplaced_title, nil}],
        root: "../",
        content: Layouts.render_unplaced(%{title: @unplaced_title}),
        pages_title: @unplaced_title,
        beta: true,
        href: @unplaced_path <> "/"
      })
    )

    %{placed: placed, unplaced: unplaced}
  end

  defp resolve_extras_navigation("normes/netex"), do: ["norms", "netex-fr"]
  defp resolve_extras_navigation("normes/siri"), do: ["norms", "siri-fr"]
  defp resolve_extras_navigation("normes/opra"), do: ["norms", "opra"]
  defp resolve_extras_navigation("normes/transmodel"), do: ["norms", "transmodel"]
  defp resolve_extras_navigation("profils/netex-fr/" <> rest), do: ["norms", "netex-fr", rest]
  defp resolve_extras_navigation("profils/siri-fr/" <> rest), do: ["norms", "siri-fr", rest]
  defp resolve_extras_navigation(path), do: [path]

  defp version_selector(["norms", profile], sources),
    do: version_selector_impl(profile, sources)

  defp version_selector(["norms", profile, rest], sources),
    do: version_selector_impl(profile, sources, rest)

  defp version_selector(_navigation, _sources), do: nil

  defp version_selector_impl(profile, sources, current_version \\ nil) do
    for source <- sources, source.id == profile do
      %{profile_id: source.id, name: current_version, profile: source.name, all: source.versions}
    end
    |> List.first()
  end

  # Relative paths of the files in `dir`. Path.wildcard skips dotfiles, like the .git
  # file of a version (it contains a local path, not to be published)
  defp list_files(dir) do
    for file <- Path.wildcard(Path.join(dir, "**")), File.regular?(file) do
      Path.relative_to(file, dir)
    end
  end

  # Writes the page of the Markdown `file` at `path` (relative to the site root) as the
  # index.html of a directory, so that its URL has no .html. Returns the title of the page
  # `assigns`: URL of `file` on GitHub, `parents` in the breadcrumb (paths relative to the
  # site root), and for the pages of a version, the version and its pages
  defp build_page(file, output_dir, path, assigns) do
    dir = page_dir(path)
    root = String.duplicate("../", length(Path.split(dir)))

    markdown =
      file
      |> File.read!()
      |> strip_invisible_whitespace()

    doc =
      MDEx.new(markdown: markdown, extension: [table: true])
      |> Navigation.attach()
      |> FrontMatter.attach()
      |> SnippetsLanguageInference.attach()
      |> MDEx.Document.run()
      |> BlockquoteToHighlight.attach()
      |> DropEmbeddedStylesheets.attach()

    front_matter = MDEx.Document.get_private(doc, :front_matter, %{})
    autonumbering? = Map.get(front_matter, "autonumbering", false) == true

    content =
      doc
      |> MDEx.to_html!(
        render: [github_pre_lang: true, full_info_string: true, unsafe: true],
        syntax_highlight: [
          engine: :lumis,
          opts: [
            formatter:
              {:html_multi_themes,
               themes: [light: "github_light", dark: "github_dark"], default_theme: "light-dark()"}
          ]
        ]
      )
      |> Dsfr.wrap_tables()
      |> Dsfr.wrap_faqs()

    {toc_tree, toc_annexes} = ToC.extract(content)
    # Hugo pages have their title in the front matter, their first h1 being a section.
    # Some pages have neither (e.g. the README of siri-fr v1.7)
    title = front_matter["title"] || first_h1(content) || Path.basename(file)

    profile_id = assigns |> Map.get(:version, %{}) |> Map.get(:profile_id, "")

    write!(
      output_dir,
      Path.join(dir, "index.html"),
      Layouts.render_page(
        Map.merge(assigns, %{
          title: title,
          breadcrumb:
            for({label, href} <- assigns.parents, do: {label, root <> href}) ++ [{title, nil}],
          root: root,
          content: content,
          toc_tree: toc_tree,
          toc_annexes: toc_annexes,
          autonumbering: autonumbering?,
          profile_id: profile_id
        })
      )
    )

    title
  end

  defp first_h1(html),
    do:
      html
      |> Floki.parse_document!()
      |> Floki.find("h1")
      |> Enum.map(&Floki.text/1)
      |> List.first()

  # `foo.md` gets the directory `foo`, and `index.md`, `_index.md` (Hugo convention) or
  # `README.md` the directory they are in
  defp page_dir(path) do
    if String.downcase(Path.basename(path)) in ["index.md", "_index.md", "readme.md"],
      do: Path.dirname(path),
      else: Path.rootname(path)
  end

  defp write_home!(output_dir, sources, extras) do
    content = Layouts.render_home(%{sources: sources, extras: extras})

    page =
      Layouts.render_page(%{
        title: "Accueil",
        root: "./",
        content: content,
        skip_main_wrapper: true,
        navigation: ["home"]
      })

    write!(output_dir, "index.html", page)
  end

  # The output directory being emptied first, a file written twice means that two pages
  # (or files) have the same URL, e.g. an extra page placed on a page of a profile: the
  # build fails instead of silently publishing only one of them
  defp write!(output_dir, path, content) do
    full_path = Path.join(output_dir, path)
    File.exists?(full_path) && raise "#{path} written twice: two pages have the same URL"
    File.mkdir_p!(Path.dirname(full_path))
    File.write!(full_path, content)
  end

  @doc "Removes soft hyphens (U+00AD) and zero-width spaces (U+200B)."
  def strip_invisible_whitespace(text) do
    text
    |> String.replace("\u00AD", "")
    |> String.replace("\u200B", "")
  end

  defp robots_txt do
    """
    User-agent: *
    Disallow: /
    """
  end

  defp copy_assets!(output_dir, remote, assets) do
    for asset <- assets, do: copy_asset!(output_dir, remote, asset)
  end

  defp copy_asset!(output_dir, remote, asset) do
    full_path = Path.join(output_dir, asset)
    download_asset!("#{remote}/#{asset}", full_path)
  end

  @doc "Downloads the file at `url` and writes it to `target_file`."
  def download_asset!(url, target_file) do
    full_path = Path.dirname(target_file)
    File.mkdir_p!(full_path)

    case :httpc.request(:get, {url, []}, [], body_format: :binary) do
      {:ok, {{_, 200, _}, _headers, body}} ->
        File.write!(target_file, body)

      {:ok, {{_, status, _}, _headers, _body}} ->
        raise "failed to download \"#{url}\": HTTP #{status}"

      {:error, reason} ->
        raise "failed to download \"#{url}\": #{inspect(reason)}"
    end
  end
end
