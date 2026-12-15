defmodule QrCodeGenSvc.Render.Shape.Dots do
  @moduledoc """
  A round dot per module. The dots fill 90% of the module, which keeps
  enough dark area for scanners that sample the middle of each module.
  """

  @behaviour QrCodeGenSvc.Render.Shape

  alias QrCodeGenSvc.Render.Path

  @radius 0.45

  @impl true
  def path(cells, _dark?),
    do: Enum.map(cells, fn {x, y} -> Path.circle(x + 0.5, y + 0.5, @radius) end)
end
