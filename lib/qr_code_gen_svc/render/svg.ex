defmodule QrCodeGenSvc.Render.Svg do
  @moduledoc """
  Draws a `QrCodeGenSvc.Matrix` as SVG.

  Drawing is in module units: the viewBox is the code plus its quiet zone,
  and `width`/`height` scale it to `@scale` pixels a module. Data modules
  are one `<path>`, so even a large code stays compact. `style.shape` picks
  the `QrCodeGenSvc.Render.Shape` strategy for the data modules, and
  `style.eyes` how `QrCodeGenSvc.Render.Eyes` draws the finder patterns.
  `QrCodeGenSvc.Render.Fill` paints both, on `style.background`, and
  `QrCodeGenSvc.Render.Logo` puts any logo in the middle.
  """

  alias QrCodeGenSvc.{Matrix, Style}
  alias QrCodeGenSvc.Render.{Eyes, Fill, Logo, Shape}

  @scale 10
  @quiet_zone 4

  @doc "Renders `matrix` in `style`."
  @spec render(Matrix.t(), Style.t()) :: binary()
  def render(%Matrix{size: size} = matrix, %Style{} = style \\ %Style{}) do
    total = size + 2 * @quiet_zone
    pixels = total * @scale
    dark? = &Matrix.dark?(matrix, &1, &2)

    data =
      matrix
      |> Matrix.dark_cells()
      |> Enum.reject(fn {x, y} -> Matrix.in_finder?(matrix, x, y) end)
      |> without_logo_area(style, size)

    IO.iodata_to_binary([
      ~s|<svg width="#{pixels}" height="#{pixels}" viewBox="0 0 #{total} #{total}" |,
      ~s|xmlns="http://www.w3.org/2000/svg">|,
      Fill.defs(style, size),
      ~s|<rect width="#{total}" height="#{total}" fill="#{style.background}"/>|,
      ~s|<g transform="translate(#{@quiet_zone} #{@quiet_zone})" fill="#{Fill.paint(style)}">|,
      data_path_open(style),
      Shape.module(style.shape).path(data, dark?),
      ~s|"/><path fill-rule="evenodd" d="|,
      Eyes.path(matrix, style.eyes),
      ~s|"/>|,
      logo(style, size),
      ~s|</g></svg>|
    ])
  end

  # Square modules sit on whole pixels, so antialiasing adds nothing to them
  # but time: crispEdges draws the same pixels faster.
  defp data_path_open(%Style{shape: :square}), do: ~s|<path shape-rendering="crispEdges" d="|
  defp data_path_open(%Style{}), do: ~s|<path d="|

  defp without_logo_area(cells, %Style{logo: nil}, _size), do: cells

  defp without_logo_area(cells, %Style{}, size) do
    area = Logo.area(size)
    Enum.reject(cells, &Logo.covers?(area, &1))
  end

  defp logo(%Style{logo: nil}, _size), do: []

  defp logo(%Style{logo: logo, background: background}, size),
    do: Logo.element(logo, size, background)

  def scale, do: @scale
  def quiet_zone, do: @quiet_zone
end
