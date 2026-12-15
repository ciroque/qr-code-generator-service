defmodule QrCodeGenSvc.Render.Shape.Rounded do
  @moduledoc "Squares with softly rounded corners, each module on its own."

  @behaviour QrCodeGenSvc.Render.Shape

  alias QrCodeGenSvc.Render.Path

  @radius 0.3

  @impl true
  def path(cells, _dark?),
    do: Enum.map(cells, fn {x, y} -> Path.rounded_rect(x, y, 1, 1, @radius) end)
end
