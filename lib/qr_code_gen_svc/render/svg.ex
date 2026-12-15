defmodule QrCodeGenSvc.Render.Svg do
  @moduledoc """
  Draws a `QrCodeGenSvc.Matrix` as SVG.

  Drawing is in module units: the viewBox is the code plus its quiet zone,
  and `width`/`height` scale it to `@scale` pixels a module. Data modules
  are one `<path>`, so even a large code stays compact.
  """

  alias QrCodeGenSvc.{Matrix, Render.Shape}

  @scale 10
  @quiet_zone 4

  @doc "Renders `matrix` with square modules, black on white."
  @spec render(Matrix.t()) :: binary()
  def render(%Matrix{size: size} = matrix) do
    total = size + 2 * @quiet_zone
    pixels = total * @scale
    shape = Shape.module(:square)

    IO.iodata_to_binary([
      ~s|<svg width="#{pixels}" height="#{pixels}" viewBox="0 0 #{total} #{total}" |,
      ~s|xmlns="http://www.w3.org/2000/svg">|,
      ~s|<rect width="#{total}" height="#{total}" fill="#ffffff"/>|,
      ~s|<g transform="translate(#{@quiet_zone} #{@quiet_zone})" fill="#000000">|,
      ~s|<path d="|,
      shape.path(Matrix.dark_cells(matrix), &Matrix.dark?(matrix, &1, &2)),
      ~s|"/></g></svg>|
    ])
  end

  def scale, do: @scale
  def quiet_zone, do: @quiet_zone
end
