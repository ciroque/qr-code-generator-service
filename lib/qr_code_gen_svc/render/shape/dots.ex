defmodule QrCodeGenSvc.Render.Shape.Dots do
  @moduledoc """
  A round dot per module. The dots fill 90% of the module, which keeps
  enough dark area for scanners that sample the middle of each module.
  """

  @behaviour QrCodeGenSvc.Render.Shape

  alias QrCodeGenSvc.Render.Path

  @radius 0.45
  @dot Path.cell_circle(@radius)

  @impl true
  def path(cells, _dark?), do: Enum.map(cells, fn {x, y} -> Path.place(@dot, x, y) end)
end
