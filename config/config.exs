import Config

# Source repositories of the published profiles, and which versions of them to publish,
# as fully qualified git refs: the releases (tags, whitelisted manually) and the main
# work-in-progress branch.
#
# Each ref must exist: `mix site.fetch` (run in CI) fails otherwise.
#
# The site lists the versions in this order (e.g. on the `profils/<profile>/` page).
#
# Later, this list could be modified dynamically (e.g. adding a contributor's pull request
# ref) to render a preview of a PR made on a source repository.
config :site_de_normes,
  sources: [
    %{
      id: "netex-fr",
      name: "NeTEx FR",
      url: "https://github.com/etalab/transport-profil-netex-fr",
      refs: ["refs/heads/v2.5-wip", "refs/tags/v2.4.0", "refs/tags/v2.3"]
    },
    %{
      id: "siri-fr",
      name: "SIRI FR",
      url: "https://github.com/etalab/transport-profil-siri-fr",
      refs: ["refs/heads/v2.0-wip", "refs/tags/v1.8.0", "refs/tags/v1.7"]
    }
  ],
  # Editorial content (presentation of the standards, governance...), not normative:
  # it evolves independently of the releases of the profiles, hence a single ref to
  # publish, usually a branch. Like the refs of the profiles, it must exist.
  extras: %{
    id: "extras",
    name: "Extras",
    url: "https://github.com/etalab/transport-normes-site-extras",
    ref: "refs/heads/stable-urls",
    # Pages placed in the site: file in the repository => path in the site
    pages: %{
      "content/gouvernance.md" => "gouvernance",
      "content/cadre_reglementaire.md" => "cadre-reglementaire",
      # NeTEx
      "content/profils/netex-fr/index.md" => "profils/netex-fr",
      "content/profils/netex-fr/v2.3.md" => "profils/netex-fr/v2.3",
      "content/profils/netex-fr/v2.4.0.md" => "profils/netex-fr/v2.4.0",
      "content/profils/netex-fr/v2.5-wip.md" => "profils/netex-fr/v2.5-wip",
      # SIRI
      "content/profils/siri-fr/index.md" => "profils/siri-fr",
      "content/profils/siri-fr/v1.7.md" => "profils/siri-fr/v1.7",
      "content/profils/siri-fr/v1.8.md" => "profils/siri-fr/v1.8",
      "content/profils/siri-fr/v2.0-wip.md" => "profils/siri-fr/v2.0-wip",
      # OpRa
      "content/profils/opra-fr/index.md" => "profils/opra-fr",
      # Transmodel
      "content/transmodel.md" => "transmodel"
    },
    # The other Markdown files of this directory are published under `a-placer/`, listed
    # together like the pages of a version of a profile, until placed
    unplaced: "content"
  }

config :floki, html_parser: Floki.HTMLParser.Html5ever

config :mdex_native, syntax_highlighter: :lumis
