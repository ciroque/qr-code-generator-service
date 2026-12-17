defmodule QrCodeGenSvc.Render.Png do
  @moduledoc """
  Turns a rendered SVG into a PNG with [resvg](https://github.com/linebender/resvg),
  so PNG output has every style, the logo and the caption, pixel for pixel
  the size of the SVG.

  resvg is called through our own NIF, `QrCodeGenSvc.Render.Png.Native`,
  which runs on dirty CPU schedulers: a render of a large code takes
  hundreds of milliseconds, too long to hold a normal scheduler.

  Text is drawn with the fonts bundled in `priv/fonts` (see
  `QrCodeGenSvc.Font`), never system fonts: the runtime image has none, and
  a caption would otherwise vanish. Generic families all map to DejaVu Sans.
  The font database is built once and kept in `:persistent_term`.

  resvg reads any file an `href` names, by relative or absolute path. Our
  SVG never names one: its only `href` is the logo's `data:` URL. That is
  checked before every render, so a renderer bug can't become a file read.
  """

  alias QrCodeGenSvc.Font
  alias QrCodeGenSvc.Render.Png.Native

  @fontdb_key {__MODULE__, :fontdb}

  # The only references our SVG may contain: an inline PNG or JPEG.
  @allowed_href ~r/\Adata:image\/(png|jpeg);base64,[A-Za-z0-9+\/]+={0,2}\z/

  @doc "Rasterises `svg`. Returns `{:ok, png}` or `{:error, reason}`."
  @spec render(binary()) :: {:ok, binary()} | {:error, term()}
  def render(svg) when is_binary(svg) do
    with :ok <- only_inline_images(svg) do
      Native.render(svg, fontdb(), resources_dir())
    end
  end

  @doc false
  def only_inline_images(svg) do
    hrefs = Regex.scan(~r/\bhref\s*=\s*["']([^"']*)["']/i, svg, capture: :all_but_first)

    if Enum.all?(hrefs, fn [href] -> Regex.match?(@allowed_href, href) end),
      do: :ok,
      else: {:error, :external_reference}
  end

  defp fontdb do
    case :persistent_term.get(@fontdb_key, nil) do
      nil ->
        files = Enum.map(Font.all(), &Path.join(fonts_dir(), &1.file))
        {:ok, db} = Native.load_fonts(files, Font.default().family)

        :persistent_term.put(@fontdb_key, db)
        db

      db ->
        db
    end
  end

  defp fonts_dir, do: Application.app_dir(:qr_code_gen_svc, "priv/fonts")

  # resvg insists on a directory for relative references, though our SVG
  # has none; the fonts directory is read-only and holds nothing else.
  defp resources_dir, do: fonts_dir()
end
