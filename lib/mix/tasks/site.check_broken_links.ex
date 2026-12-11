defmodule Mix.Tasks.Site.CheckBrokenLinks do
  @shortdoc "Check that all internal links in _site/ are valid"
  use Mix.Task

  @output_dir "_site"

  @impl Mix.Task
  def run(_args) do
    output_dir = Path.expand(@output_dir, File.cwd!())

    unless File.dir?(output_dir) do
      Mix.shell().error("_site/ directory not found. Run `mix site.build` first.")
      System.halt(1)
    end

    html_files =
      for file <- Path.wildcard(Path.join(output_dir, "**/*.html")),
          do: Path.expand(file, File.cwd!())

    broken_links = check_all(html_files, output_dir)
    report(broken_links)
  end

  defp check_all(files, output_dir) do
    Enum.flat_map(files, fn file ->
      extract_internal_links(file)
      |> Enum.map(fn {href, line} ->
        case check_link(output_dir, href, file) do
          :ok -> nil
          {:error, reason} -> %{file: file, href: href, line: line, reason: reason}
        end
      end)
      |> Enum.reject(&is_nil/1)
    end)
  end

  defp extract_internal_links(file) do
    content = File.read!(file)
    lines = String.split(content, "\n")

    for {line_content, line_num} <- Enum.with_index(lines, 1),
        matches = Regex.scan(~r/href="([^"]*)"/, line_content, capture: :all_but_first),
        hrefs = List.flatten(matches),
        href <- hrefs,
        starts_with_internal?(href) do
      {href, line_num}
    end
  end

  defp starts_with_internal?(href) do
    case String.split(href, "#", parts: 2) do
      [path] -> String.starts_with?(path, ["/", "./", "../"])
      [path, _anchor] -> String.starts_with?(path, ["/", "./", "../"])
      _ -> false
    end
  end

  defp parse_link(href) do
    case String.split(href, "#", parts: 2) do
      [path] -> {path, nil}
      [path, anchor] when anchor != "" -> {path, anchor}
      [path, ""] -> {path, nil}
      _ -> {href, nil}
    end
  end

  defp resolve_path(output_dir, source_file, link_path) do
    # Use the relative path of the source file within the output directory
    relative_source = Path.relative_to(source_file, output_dir)
    source_dir = Path.dirname(relative_source)

    case String.starts_with?(link_path, "/") do
      true ->
        Path.join(output_dir, String.replace_prefix(link_path, "/", ""))

      false ->
        if link_path == "",
          do: Path.join([output_dir, source_dir]),
          else: Path.join([output_dir, source_dir, link_path])
    end
    |> normalize_path()
  end

  defp normalize_path(path) do
    {is_absolute, parts} =
      case String.split(path, "/") do
        ["" | rest] -> {true, rest}
        parts -> {false, parts}
      end

    normalized =
      Enum.reduce(parts, [], fn
        "..", [".." | _] = acc -> [".." | acc]
        "..", [_ | rest] -> rest
        ".", rest -> rest
        part, rest -> [part | rest]
      end)
      |> Enum.reverse()
      |> Path.join()

    if is_absolute, do: "/" <> normalized, else: normalized
  end

  defp check_link(output_dir, href, source_file) do
    {path, anchor} = parse_link(href)
    resolved_path = resolve_path(output_dir, source_file, path)

    case determine_check_path(resolved_path) do
      nil ->
        {:error, "target not found"}

      check_path ->
        if anchor && Path.extname(check_path) == ".html" do
          if check_anchor(check_path, anchor),
            do: :ok,
            else: {:error, "id=\"#{anchor}\" not found on target page"}
        else
          :ok
        end
    end
  end

  defp determine_check_path(resolved_path) do
    cond do
      File.dir?(resolved_path) ->
        index_path = Path.join(resolved_path, "index.html")
        if File.exists?(index_path), do: index_path, else: nil

      File.regular?(resolved_path) ->
        resolved_path

      true ->
        nil
    end
  end

  defp check_anchor(file, anchor) do
    content = File.read!(file)
    {:ok, doc} = Floki.parse_document(content)
    Floki.find(doc, "[id=\"#{anchor}\"]") |> Enum.any?()
  end

  defp report(broken_links) do
    if Enum.empty?(broken_links) do
      Mix.shell().info("All internal links are valid.")
      System.halt(0)
    else
      for %{file: file, href: href, line: line, reason: reason} <- broken_links do
        Mix.shell().error("broken link: #{file}:#{line} → href=\"#{href}\" (#{reason})")
      end

      count = length(broken_links)
      Mix.shell().error("\n#{count} broken link(s) found.")
      System.halt(1)
    end
  end
end
