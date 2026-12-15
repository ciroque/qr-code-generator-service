defmodule QrCodeGenSvc.Render.Svg do
  @moduledoc """
  Draws a `QrCodeGenSvc.Matrix` as SVG.

  Drawing is in module units: the viewBox is the code plus its quiet zone,
  and `width`/`height` scale it to `@scale` pixels a module. Data modules
  are one `<path>`, so even a large code stays compact. `style.shape` picks
  the `QrCodeGenSvc.Render.Shape` strategy for the data modules; the
  finder patterns are always drawn square so scanners can find them.
  """

  alias QrCodeGenSvc.{Matrix, Render.Shape, Style}

  @scale 10
  @quiet_zone 4

  @doc "Renders `matrix` in `style`."
  @spec render(Matrix.t(), Style.t()) :: binary()
  def render(%Matrix{size: size} = matrix, %Style{} = style \\ %Style{}) do
    total = size + 2 * @quiet_zone
    pixels = total * @scale
    dark? = &Matrix.dark?(matrix, &1, &2)

    {finders, data} =
      Enum.split_with(Matrix.dark_cells(matrix), fn {x, y} -> Matrix.in_finder?(matrix, x, y) end)

    IO.iodata_to_binary([
      ~s|<svg width="#{pixels}" height="#{pixels}" viewBox="0 0 #{total} #{total}" |,
      ~s|xmlns="http://www.w3.org/2000/svg">|,
      ~s|<rect width="#{total}" height="#{total}" fill="#ffffff"/>|,
      ~s|<g transform="translate(#{@quiet_zone} #{@quiet_zone})" fill="#000000">|,
      ~s|<path d="|,
      Shape.module(style.shape).path(data, dark?),
      Shape.module(:square).path(finders, dark?),
      ~s|"/></g></svg>|
    ])
  end

  def scale, do: @scale
  def quiet_zone, do: @quiet_zone
end
