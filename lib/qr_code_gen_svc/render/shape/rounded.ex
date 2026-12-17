defmodule QrCodeGenSvc.Render.Shape.Rounded do
  @moduledoc "Squares with softly rounded corners, each module on its own."

  @behaviour QrCodeGenSvc.Render.Shape

  alias QrCodeGenSvc.Render.Path

  @radius 0.3
  @module Path.cell_rect({@radius, @radius, @radius, @radius})

  @impl true
  def path(cells, _dark?), do: Enum.map(cells, fn {x, y} -> Path.place(@module, x, y) end)
end
