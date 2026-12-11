defmodule SiteDeNormes.DSFR do
  @moduledoc "DSFR (Design System de l'État Français) components."
  use Phoenix.Component

  # ── Breadcrumb ─────────────────────────────────────────────────────────

  @doc "Renders the DSFR breadcrumb, the last link being the current page."
  attr :links, :list, default: nil, doc: "`{label, href}` from the home page to the current page."
  slot :inner_block, doc: "Shown after the current page."

  def breadcrumb(assigns) do
    ~H"""
    <nav :if={@links} class="fr-breadcrumb" role="navigation" aria-label="vous êtes ici :">
      <button class="fr-breadcrumb__button" aria-expanded="false" aria-controls="breadcrumb">
        Voir le fil d’Ariane
      </button>
      <div class="fr-collapse" id="breadcrumb">
        <ol class="fr-breadcrumb__list">
          <li :for={{{label, href}, index} <- Enum.with_index(@links, 1)}>
            <a :if={index < length(@links)} class="fr-breadcrumb__link" href={href}>{label}</a>
            <a :if={index == length(@links)} class="fr-breadcrumb__link" aria-current="page">
              {label}
            </a>
            <span :if={index == length(@links) && @inner_block != []} class="fr-breadcrumb__after">
              {render_slot(@inner_block)}
            </span>
          </li>
        </ol>
      </div>
    </nav>
    """
  end

  # ── Navigation Tile ────────────────────────────────────────────────────

  attr :title, :string, required: true
  attr :url, :string, required: true
  attr :description, :string, default: nil
  attr :detail, :string, default: nil
  attr :label, :string, default: nil
  attr :pictogram_src, :string, required: true

  def tile(assigns) do
    ~H"""
    <div class="fr-tile fr-enlarge-link">
      <div class="fr-tile__body">
        <div class="fr-tile__content">
          <h3 class="fr-tile__title">
            <a href={@url}>{@title}</a>
          </h3>
          <p :if={@description} class="fr-tile__desc">{@description}</p>
          <p :if={@detail} class="fr-tile__detail">{@detail}</p>
          <div :if={@label} class="fr-tile__start">
            <p class="fr-badge fr-badge--purple-glycine">{@label}</p>
          </div>
        </div>
      </div>
      <div class="fr-tile__header">
        <div class="fr-tile__pictogram">
          <.pictogram src={@pictogram_src} />
        </div>
      </div>
    </div>
    """
  end

  # ── Pictogram ──────────────────────────────────────────────────────────

  attr :src, :string, required: true

  def pictogram(assigns) do
    ~H"""
    <svg aria-hidden="true" class="fr-artwork" viewBox="0 0 80 80" width="80px" height="80px">
      <use class="fr-artwork-decorative" href={"#{@src}#artwork-decorative"}></use>
      <use class="fr-artwork-minor" href={"#{@src}#artwork-minor"}></use>
      <use class="fr-artwork-major" href={"#{@src}#artwork-major"}></use>
    </svg>
    """
  end

  # ── Table of Contents ──────────────────────────────────────────────────

  @doc "Renders the DSFR summary navigation for a page's table of contents."
  attr :tree, :list, default: [], doc: "Standard headings extracted from the markdown."

  attr :annexes, :list,
    default: [],
    doc: "Annex headings extracted from inside div.annexes blocks."

  attr :title, :string, default: "Table des matières", doc: "Title of the TOC nav."

  def table_of_content(assigns) do
    ~H"""
    <nav
      :if={@tree && @tree != []}
      class="fr-summary fr-container fr-my-6w"
      role="navigation"
      aria-labelledby="fr-summary-title"
    >
      <.section id="fr-summary-title" title={@title} entries={@tree} />
      <.section
        :if={@annexes && @annexes != []}
        id="fr-summary-annexes-title"
        title="Annexes"
        entries={@annexes}
        class="annexes"
      />
    </nav>
    """
  end

  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :entries, :list, required: true
  attr :class, :string, default: nil

  defp section(assigns) do
    ~H"""
    <h2 class="fr-summary__title" id={@id}>{@title}</h2>
    <.entries entries={@entries} class={assigns[:class]} />
    """
  end

  attr :entries, :list, required: true
  attr :class, :string, default: nil
  attr :level, :integer, default: 1

  defp entries(assigns) do
    ~H"""
    <ol :if={@entries != []} {entries_extra_args(@class)}>
      <.entry :for={heading <- @entries} {heading} level={@level} />
    </ol>
    """
  end

  defp entries_extra_args(class) do
    [] |> put_if(not is_nil(class), :class, class)
  end

  attr :id, :string, required: true
  attr :text, :string, required: true
  attr :children, :list, default: []
  attr :hide_numbering, :boolean, default: false
  attr :level, :integer, required: true

  defp entry(assigns) do
    ~H"""
    <li>
      <.entry_link {assigns} />
      <.entries :if={@children} entries={@children} level={@level + 1} />
    </li>
    """
  end

  defp entry_link(assigns) do
    ~H"""
    <a
      class="fr-summary__link"
      href={"##{@id}"}
      data-level={@level}
      {entry_link_extra_attrs(@hide_numbering)}
    >
      {@text}
    </a>
    """
  end

  defp entry_link_extra_attrs(hide_numbering?) do
    []
    |> put_if(hide_numbering?, :"data-hide-numbering", "true")
  end

  defp put_if(attrs, true, key, value), do: Keyword.put(attrs, key, value)
  defp put_if(attrs, false, _key, _value), do: attrs

  # ── Main navigation ────────────────────────────────────────────────────

  attr :current, :list, default: nil

  def main_navigation(assigns) do
    ~H"""
    <nav class="fr-nav" role="navigation" aria-label="Menu principal">
      <ul class="fr-nav__list">
        <li class="fr-nav__item">
          <a class="fr-nav__link" href="/" target="_self" {current_page(@current, ["home"])}>Accueil</a>
        </li>
        <li class="fr-nav__item">
          <a
            class="fr-nav__link"
            href="/cadre-reglementaire"
            target="_self"
            {current_page(@current, ["cadre-reglementaire"])}
          >Cadre réglementaire</a>
        </li>
        <li class="fr-nav__item">
          <button
            aria-expanded="false"
            aria-controls="collapse-menu-01"
            type="menu"
            class="fr-nav__btn"
            {current_menu(@current, ["norms"])}
          >Normes et profils</button>
          <div class="fr-collapse fr-menu" id="collapse-menu-01">
            <ul class="fr-menu__list">
              <li>
                <a
                  href="/normes/netex/"
                  class="fr-nav__link"
                  {current_page(@current, ["norms", "netex-fr"])}
                >NeTEx</a>
              </li>
              <li>
                <a
                  href="/normes/siri/"
                  class="fr-nav__link"
                  {current_page(@current, ["norms", "siri-fr"])}
                >SIRI</a>
              </li>
              <li>
                <a
                  href="/normes/opra/"
                  class="fr-nav__link"
                  {current_page(@current, ["norms", "opra"])}
                >OpRa</a>
              </li>
            </ul>
          </div>
        </li>
        <li class="fr-nav__item">
          <a
            class="fr-nav__link"
            href="/gouvernance/"
            target="_self"
            {current_page(@current, ["gouvernance"])}
          >Communauté et gouvernance</a>
        </li>
      </ul>
    </nav>
    """
  end

  defp current_page(nil, _target), do: []

  defp current_page(current, prefix) do
    if List.starts_with?(current, prefix) do
      ["aria-current": "page"]
    else
      []
    end
  end

  defp current_menu(nil, _prefix), do: []

  defp current_menu(current, prefix) do
    if List.starts_with?(current, prefix) do
      ["aria-current": "true"]
    else
      []
    end
  end

  # ── Version selector ───────────────────────────────────────────────────

  # Version selector: a button opening a menu of links (DSFR menu of the main
  # navigation, opened and closed by the DSFR JS). Links rather than a <select>, which
  # would change page on change (RGAA 7.4). Outside of fr-header__brand: its
  # fr-enlarge-link would cover the button

  # Example:
  #
  # ```heex
  # <.version_selector root="http://localhost:5000/some-url" profile="NeTEx FR" current_version="v2.4.0" versions={[%{path: "/path/to/v2.4.0", name: "V2.4.0"}, %{path: "/path/to/v2.3.0", name: "V2.3.0"}]} />
  # ```

  attr :root, :string, required: true
  attr :profile, :string, required: true
  attr :current_version, :string, default: nil
  attr :versions, :list, required: true

  def version_selector(assigns) do
    ~H"""
    <nav
      class="fr-header__tools fr-nav version-menu fr-px-2w"
      role="navigation"
      aria-label={"Versions du profil #{@profile}"}
    >
      <div class="fr-nav__item">
        <button
          type="button"
          class="fr-btn fr-btn--tertiary fr-btn--sm fr-btn--icon-right fr-icon-arrow-down-s-line"
          aria-expanded="false"
          aria-controls="version-menu"
        >
          <%= if @current_version do %>
            {@profile} {@current_version}
          <% else %>
            {@profile} Sélecteur de version
          <% end %>
        </button>
        <div class="fr-collapse fr-menu" id="version-menu">
          <ul class="fr-menu__list">
            <li :for={version <- @versions}>
              <a
                class="fr-nav__link"
                href={@root <> version.path <> "/"}
                aria-current={if version.name == @current_version, do: "true"}
              >
                {version.name}
              </a>
            </li>
          </ul>
        </div>
      </div>
    </nav>
    """
  end
end
